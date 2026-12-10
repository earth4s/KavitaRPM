using System;
using Kavita.Models.Entities.User;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage.ValueConversion;

namespace Kavita.Database;

/// <summary>Uses its own migration history and baseline, without replaying SQLite migrations.</summary>
public sealed class PostgreSqlDataContext(DbContextOptions<PostgreSqlDataContext> options) : DataContext(options)
{
    public static void ConfigureProvider(DbContextOptionsBuilder options, string connectionString)
    {
        options.UseNpgsql(connectionString, provider => provider
            .CommandTimeout(60)
            .UseQuerySplittingBehavior(QuerySplittingBehavior.SplitQuery));
        options.EnableDetailedErrors();
    }

    protected override void ConfigureConventions(ModelConfigurationBuilder builder)
    {
        base.ConfigureConventions(builder);
        // SQLite stores wall-clock ticks without a time-zone kind. Kavita has separate local and UTC fields.
        builder.Properties<DateTime>()
            .HaveConversion<WallClockDateTimeConverter>()
            .HaveColumnType("timestamp without time zone");
    }

    protected override void OnModelCreating(ModelBuilder builder)
    {
        base.OnModelCreating(builder);

        // Npgsql stores these lists as arrays. A SQL literal has stable migration equality.
        var profile = builder.Entity<AppUserReadingProfile>();
        foreach (var name in new[] { nameof(AppUserReadingProfile.LibraryIds),
                     nameof(AppUserReadingProfile.SeriesIds), nameof(AppUserReadingProfile.DeviceIds) })
        {
            var property = profile.Property(name);
            property.HasDefaultValue(null);
            property.HasDefaultValueSql("ARRAY[]::integer[]");
        }
    }

    private sealed class WallClockDateTimeConverter() : ValueConverter<DateTime, DateTime>(
        value => DateTime.SpecifyKind(value, DateTimeKind.Unspecified),
        value => value);
}
