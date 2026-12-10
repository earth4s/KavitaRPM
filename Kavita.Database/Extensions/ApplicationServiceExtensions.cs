using System;
using Kavita.API.Database;
using Kavita.Common.EnvironmentInfo;
using Kavita.Database.Interceptors;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using NeoSmart.Caching.Sqlite;

namespace Kavita.Database.Extensions;

public static class ApplicationServiceExtensions
{
    public static void AddKavitaDatabases(this IServiceCollection services, IConfiguration configuration)
    {
        services.AddSqliteCache("config/cache.db");

        var provider = configuration["Database:Provider"];
        if (string.IsNullOrEmpty(provider) || provider.Equals("SQLite", StringComparison.OrdinalIgnoreCase))
        {
            services.AddSqLite();
            services.AddScoped<IDataContext, DataContext>();
        }
        else if (provider.Equals("PostgreSQL", StringComparison.OrdinalIgnoreCase))
        {
            var connectionString = Environment.GetEnvironmentVariable("KAVITA_POSTGRES_CONNECTION_STRING");
            if (string.IsNullOrWhiteSpace(connectionString))
                throw new InvalidOperationException("Set KAVITA_POSTGRES_CONNECTION_STRING for the PostgreSQL prototype.");

            services.AddDbContextPool<DataContext, PostgreSqlDataContext>(options =>
                PostgreSqlDataContext.ConfigureProvider(options, connectionString));
            services.AddScoped<IDataContext>(sp => sp.GetRequiredService<DataContext>());
        }
        else
        {
            throw new InvalidOperationException("Database:Provider must be SQLite or PostgreSQL.");
        }

        services.AddScoped<IUnitOfWork, UnitOfWork>();

        // Store keys inside database, such that cookies can be decrypted between container restarts
        services.AddDataProtection()
            .PersistKeysToDbContext<DataContext>()
            .SetApplicationName(BuildInfo.AppName);
    }

    private static void AddSqLite(this IServiceCollection services)
    {
        services.AddDbContextPool<DataContext>(options =>
        {
            options.UseSqlite("Data source=config/kavita.db", builder =>
            {
                builder.UseQuerySplittingBehavior(QuerySplittingBehavior.SplitQuery);
                // Must exceed the SQLite busy_timeout (30s) applied by SqlitePragmaInterceptor,
                // otherwise EF cancels the command before SQLite's writer-lock wait can finish.
                builder.CommandTimeout(60);
            });
            options.AddInterceptors(new SqlitePragmaInterceptor());
            options.EnableDetailedErrors();
            options.EnableSensitiveDataLogging();
            options.ConfigureWarnings(warnings =>
                warnings.Ignore(RelationalEventId.PendingModelChangesWarning));
        });
    }
}
