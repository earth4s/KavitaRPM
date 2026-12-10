using Kavita.Database;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;

namespace Kavita.Server;

public sealed class PostgreSqlDesignTimeFactory : IDesignTimeDbContextFactory<PostgreSqlDataContext>
{
    public PostgreSqlDataContext CreateDbContext(string[] args)
    {
        var options = new DbContextOptionsBuilder<PostgreSqlDataContext>();
        // Scaffolding needs a provider, not a live database. Migration commands must pass --connection.
        PostgreSqlDataContext.ConfigureProvider(options, "Host=127.0.0.1;Port=1;Database=kavita_design");
        return new PostgreSqlDataContext(options.Options);
    }
}
