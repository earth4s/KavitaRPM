using System;
using System.Collections.Generic;
using Kavita.API.Database;
using Kavita.Database.Extensions;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace Kavita.Database.Tests;

public sealed class DatabaseProviderTests
{
    [Fact]
    public void NoProviderSelectsSQLiteWithExistingMigrations()
    {
        var services = new ServiceCollection();
        services.AddKavitaDatabases(new ConfigurationBuilder().Build());
        using var provider = services.BuildServiceProvider();
        using var scope = provider.CreateScope();
        var context = scope.ServiceProvider.GetRequiredService<DataContext>();

        Assert.True(context.Database.IsSqlite());
        Assert.Contains("config/kavita.db", context.Database.GetConnectionString());
        Assert.Contains("20261206132230_LibraryScanOutcome", context.Database.GetMigrations());
        Assert.DoesNotContain("20261210170839_PostgreSqlBaseline", context.Database.GetMigrations());
        Assert.DoesNotContain("20261217200000_KoboSyncAndScanOutcome", context.Database.GetMigrations());
    }

    [Fact]
    public void UnknownProviderDoesNotFallBackToSQLite()
    {
        var configuration = new ConfigurationBuilder().AddInMemoryCollection(
            new Dictionary<string, string?> { ["Database:Provider"] = "MariaDB" }).Build();

        Assert.Throws<InvalidOperationException>(() => new ServiceCollection().AddKavitaDatabases(configuration));
    }

    [Fact]
    public void PostgreSqlResolvesTheSameScopedContextThroughTheInterface()
    {
        const string key = "KAVITA_POSTGRES_CONNECTION_STRING";
        var previous = Environment.GetEnvironmentVariable(key);
        try
        {
            Environment.SetEnvironmentVariable(key, "Host=localhost;Database=model_only");
            var configuration = new ConfigurationBuilder().AddInMemoryCollection(
                new Dictionary<string, string?> { ["Database:Provider"] = "PostgreSQL" }).Build();
            var services = new ServiceCollection();
            services.AddKavitaDatabases(configuration);
            using var provider = services.BuildServiceProvider();
            using var scope = provider.CreateScope();
            var context = scope.ServiceProvider.GetRequiredService<DataContext>();

            Assert.IsType<PostgreSqlDataContext>(context);
            Assert.Same(context, scope.ServiceProvider.GetRequiredService<IDataContext>());
        }
        finally
        {
            Environment.SetEnvironmentVariable(key, previous);
        }
    }

    [Fact]
    public void PostgreSqlModelUsesItsOwnMigrationsAndMatchesSnapshot()
    {
        var options = new DbContextOptionsBuilder<PostgreSqlDataContext>();
        PostgreSqlDataContext.ConfigureProvider(options, "Host=localhost;Database=model_only");
        using var context = new PostgreSqlDataContext(options.Options);

        Assert.True(context.Database.IsNpgsql());
        const string baseline = "20261210170839_PostgreSqlBaseline";
        const string upgrade = "20261217200000_KoboSyncAndScanOutcome";
        Assert.Equal(new[] { baseline, upgrade }, context.Database.GetMigrations());
        Assert.False(context.Database.HasPendingModelChanges());

        var migrator = context.GetService<IMigrator>();
        var sql = migrator.GenerateScript(baseline, upgrade);
        Assert.Contains("CREATE TABLE \"KoboDeviceProfile\"", sql);
        Assert.Contains("\"OnDeckIds\" integer[]", sql);
        Assert.Contains("LastOutcomeAtUtc", sql);
        Assert.DoesNotContain("CREATE TABLE \"KoboSyncPoints\"", sql);
        Assert.Contains("DROP TABLE \"KoboDeviceProfile\"", migrator.GenerateScript(upgrade, baseline));
    }
}
