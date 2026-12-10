using System;
using System.IO;
using System.IO.Abstractions;
using System.Linq;
using System.Security.Cryptography;
using System.Threading;
using System.Threading.Tasks;
using Kavita.API.Database;
using Kavita.API.Services;
using Kavita.Common;
using Kavita.Common.EnvironmentInfo;
using Kavita.Database;
using Kavita.Database.Extensions;
using Kavita.Models.Entities.Enums;
using Kavita.Models.Entities.User;
using Kavita.Server.Logging;
using Kavita.Server.ManualMigrations;
using Kavita.Services;
using Kavita.Services.SignalR;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Server.Kestrel.Core;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using NetVips;
using Serilog;
using Serilog.Events;
using Serilog.Formatting.Display;
using Serilog.Sinks.AspNetCore.SignalR.Extensions;
using Log = Serilog.Log;

namespace Kavita.Server;

public class Program
{
    private static readonly int HttpPort = Configuration.Port;

    protected Program()
    {
    }

    public static async Task Main(string[] args)
    {
        Console.OutputEncoding = System.Text.Encoding.UTF8;
        Log.Logger = new LoggerConfiguration()
            .WriteTo.Console(new MessageTemplateTextFormatter(LogLevelOptions.OutputTemplate))
            .MinimumLevel
            .Information()
            .CreateBootstrapLogger();

        var directoryService = new DirectoryService(null!, new FileSystem());


        // Check if this is the first time running and if so, rename appsettings-init.json to appsettings.json
        HandleFirstRunConfiguration();


        // Before anything, check if JWT has been generated properly or if user still has default
        EnsureJwtTokenKey();

        try
        {
            var host = CreateHostBuilder(args).Build();

            using var scope = host.Services.CreateScope();
            var services = scope.ServiceProvider;
            var unitOfWork = services.GetRequiredService<IUnitOfWork>();

            InitNetVips();

            var migrationService = services.GetRequiredService<IMigrationService>();
            var context = services.GetRequiredService<DataContext>();
            var isSqlite = context.Database.IsSqlite();
            var logger = services.GetRequiredService<ILogger<Program>>();
            try
            {
                if (isSqlite)
                {
                    await migrationService.CreateSnapshot();
                    await migrationService.RunPreMigrations();
                }
                else
                {
                    if (File.Exists(Path.Join(Directory.GetCurrentDirectory(), "config/kavita.db")))
                        throw new InvalidOperationException("The PostgreSQL prototype requires an isolated config directory without kavita.db. No SQLite data is imported.");

                    logger.LogWarning("PostgreSQL prototype enabled. Built-in database backup and debug export are unavailable.");
                }

                var appLifetime = services.GetRequiredService<IHostApplicationLifetime>();
                using var timeoutCts = new CancellationTokenSource(TimeSpan.FromMinutes(5));
                using var linkedCts = CancellationTokenSource.CreateLinkedTokenSource(
                    appLifetime.ApplicationStopping,
                    timeoutCts.Token
                );

                try
                {
                    if (!isSqlite && !await context.Database.CanConnectAsync(linkedCts.Token))
                        throw new InvalidOperationException("Cannot connect to the PostgreSQL prototype database. Create a dedicated empty database and verify the connection.");

                    await context.Database.MigrateAsync(linkedCts.Token);
                }
                catch (OperationCanceledException) when (timeoutCts.IsCancellationRequested)
                {
                    logger.LogCritical("Database migrations did not finish within 5 minutes");
                    throw;
                }
                catch (OperationCanceledException)
                {
                    logger.LogCritical("Database migration cancelled due to shutdown signal");
                    throw;
                }

                // Seed anything that should be there on setup
                await Seed.SeedRoles(services.GetRequiredService<RoleManager<AppRole>>());
                await Seed.SeedSettings(context, directoryService);
                await Seed.SeedThemes(context);
                await Seed.SeedFonts(context);
                await Seed.SeedDefaultStreams(unitOfWork);
                await Seed.SeedDefaultSideNavStreams(unitOfWork);
                await Seed.SeedMetadataSettings(context);
                await Seed.SeedDefaultHighlightSlots(unitOfWork);
                await Seed.SeedScrobbleProviders(context);

                if (isSqlite)
                {
                    await migrationService.RunPostMigrations();
                    migrationService.DeleteSnapshot();
                }
            }
            catch (Exception ex)
            {
                if (isSqlite)
                    await migrationService.RestoreDatabase(ex);
                else
                    logger.LogCritical(ex, "PostgreSQL initialization failed; no SQLite snapshot was restored");
                Environment.ExitCode = 1;
                return;
            }

            if (isSqlite)
                logger.LogInformation("Database journal mode is {JournalMode}", await context.Database.GetJournalModeAsync());

            // Update the logger with the log level
            var settings = await unitOfWork.SettingsRepository.GetSettingsDtoAsync();
            LogLevelOptions.SwitchLogLevel(settings.LoggingLevel);

            await host.RunAsync();
        } catch (Exception ex)
        {
            Log.Fatal(ex, "Host terminated unexpectedly");
            Environment.ExitCode = 1;
        } finally
        {
            await Log.CloseAndFlushAsync();
        }
    }

    private static void EnsureJwtTokenKey()
    {
        if (Configuration.CheckIfJwtTokenSet() || Environment.GetEnvironmentVariable("ASPNETCORE_ENVIRONMENT") == Environments.Development) return;

        Log.Logger.Information("Generating JWT TokenKey for encrypting user sessions...");
        var rBytes = new byte[256];
        RandomNumberGenerator.Create().GetBytes(rBytes);
        Configuration.JwtToken = Convert.ToBase64String(rBytes).Replace("/", string.Empty);
    }

    private static void HandleFirstRunConfiguration()
    {
        var firstRunConfigFilePath = Path.Join(Directory.GetCurrentDirectory(), "config/appsettings-init.json");
        var actualRunConfigFilePath = Path.Join(Directory.GetCurrentDirectory(), "config/appsettings.json");
        if (File.Exists(firstRunConfigFilePath) && !File.Exists(actualRunConfigFilePath))
        {
            File.Move(firstRunConfigFilePath, actualRunConfigFilePath);
        }
    }

    private static IHostBuilder CreateHostBuilder(string[] args) =>
        Host.CreateDefaultBuilder(args)
            .UseSerilog((ctx, _, configuration) =>
            {
                LogLevelOptions.CreateConfig(ctx, configuration);
            })
            .ConfigureAppConfiguration((hostingContext, config) =>
            {
                config.Sources.Clear();

                var env = hostingContext.HostingEnvironment;

                config.AddJsonFile("config/appsettings.json", optional: true, reloadOnChange: false)
                    .AddJsonFile($"config/appsettings.{env.EnvironmentName}.json",
                        optional: true, reloadOnChange: false);
            })
            .ConfigureWebHostDefaults(webBuilder =>
            {
                webBuilder.UseKestrel((opts) =>
                {
                    var ipAddresses = Configuration.IpAddresses;
                    if (OsInfo.IsDocker || string.IsNullOrEmpty(ipAddresses) || ipAddresses.Equals(Configuration.DefaultIpAddresses))
                    {
                        opts.ListenAnyIP(HttpPort, options => { options.Protocols = HttpProtocols.Http1AndHttp2; });
                    }
                    else
                    {
                        foreach (var ipAddress in ipAddresses.Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries))
                        {
                            try
                            {
                                var address = System.Net.IPAddress.Parse(ipAddress.Trim());
                                opts.Listen(address, HttpPort, options => { options.Protocols = HttpProtocols.Http1AndHttp2; });
                            }
                            catch (Exception ex)
                            {
                                Log.Fatal(ex, "Could not parse ip address {IPAddress}", ipAddress);
                            }
                        }
                    }
                });

                webBuilder.UseStartup<Startup>();
            });

    /// <summary>
    /// Ensure NetVips does not cache
    /// </summary>
    /// <remarks>https://github.com/kleisauke/net-vips/issues/6#issuecomment-394379299</remarks>
    private static void InitNetVips()
    {
        Cache.MaxFiles = 0;
        NetVips.NetVips.BlockUntrusted = true;
    }
}
