using Microsoft.EntityFrameworkCore.Migrations;
using Npgsql.EntityFrameworkCore.PostgreSQL.Metadata;

#nullable disable

namespace Kavita.Database.Migrations.PostgreSql
{
    /// <inheritdoc />
    public partial class KoboSyncAndScanOutcome : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<int>(
                name: "Provider",
                table: "ScrobbleError",
                type: "integer",
                nullable: false,
                defaultValue: 0);

            // The prototype baseline allowed nulls. Preserve all existing sync positions.
            migrationBuilder.Sql("""
                UPDATE "KoboSyncPoints" SET
                    "RemovedChapterIds" = COALESCE("RemovedChapterIds", '[]'),
                    "KoboDeviceId" = COALESCE("KoboDeviceId", ''),
                    "ChapterIds" = COALESCE("ChapterIds", ARRAY[]::integer[]),
                    "CollectionsIds" = COALESCE("CollectionsIds", ARRAY[]::integer[]),
                    "ReadingListsIds" = COALESCE("ReadingListsIds", ARRAY[]::integer[])
                WHERE "RemovedChapterIds" IS NULL OR "KoboDeviceId" IS NULL
                    OR "ChapterIds" IS NULL OR "CollectionsIds" IS NULL OR "ReadingListsIds" IS NULL;
                """);

            migrationBuilder.Sql("""
                ALTER TABLE "KoboSyncPoints"
                    ALTER COLUMN "RemovedChapterIds" SET NOT NULL,
                    ALTER COLUMN "KoboDeviceId" SET NOT NULL,
                    ALTER COLUMN "ChapterIds" SET NOT NULL,
                    ALTER COLUMN "CollectionsIds" SET NOT NULL,
                    ALTER COLUMN "ReadingListsIds" SET NOT NULL;
                """);

            migrationBuilder.AddColumn<string>(
                name: "ChapterPositions",
                table: "KoboSyncPoints",
                type: "TEXT",
                nullable: false,
                defaultValue: "{}");

            migrationBuilder.AddColumn<int>(
                name: "ClientDeviceId",
                table: "KoboSyncPoints",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<int[]>(
                name: "OnDeckIds",
                table: "KoboSyncPoints",
                type: "integer[]",
                nullable: false,
                defaultValueSql: "ARRAY[]::integer[]");

            migrationBuilder.Sql("""ALTER TABLE "KoboSyncPoints" ALTER COLUMN "OnDeckIds" DROP DEFAULT;""");

            migrationBuilder.AlterColumn<string>(
                name: "KoboSyncPreferences",
                table: "AppUserPreferences",
                type: "TEXT",
                nullable: true,
                defaultValue: "{\"SyncItemLimit\":100,\"ForwardToKoboStore\":true,\"CreateOnDeckCollection\":true,\"LibrarySyncEnabled\":false,\"SyncLibraries\":[],\"ReadingListSyncEnabled\":false,\"SyncReadingLists\":[],\"CollectionSyncEnabled\":false,\"SyncCollections\":[],\"ManagedCollection\":0,\"HasManagedCollection\":false}",
                oldClrType: typeof(string),
                oldType: "TEXT",
                oldNullable: true,
                oldDefaultValue: "{\"SyncItemLimit\":100,\"ForwardToKoboStore\":true,\"LibrarySyncEnabled\":false,\"SyncLibraries\":[],\"ReadingListSyncEnabled\":false,\"SyncReadingLists\":[],\"CollectionSyncEnabled\":false,\"SyncCollections\":[],\"ManagedCollection\":0,\"HasManagedCollection\":false}");

            migrationBuilder.CreateIndex(
                name: "IX_KoboSyncPoints_ClientDeviceId",
                table: "KoboSyncPoints",
                column: "ClientDeviceId");

            migrationBuilder.AddForeignKey(
                name: "FK_KoboSyncPoints_ClientDevice_ClientDeviceId",
                table: "KoboSyncPoints",
                column: "ClientDeviceId",
                principalTable: "ClientDevice",
                principalColumn: "Id");

            migrationBuilder.CreateTable(
                name: "KoboDeviceProfile",
                columns: table => new
                {
                    Id = table.Column<int>(type: "integer", nullable: false)
                        .Annotation("Npgsql:ValueGenerationStrategy", NpgsqlValueGenerationStrategy.IdentityByDefaultColumn),
                    Preset = table.Column<int>(type: "integer", nullable: false),
                    ReadingDirectionOverride = table.Column<int>(type: "integer", nullable: true),
                    Width = table.Column<int>(type: "integer", nullable: false),
                    Height = table.Column<int>(type: "integer", nullable: false),
                    IsGreyscale = table.Column<bool>(type: "boolean", nullable: false),
                    KoboModelId = table.Column<string>(type: "text", nullable: false),
                    KoboDeviceId = table.Column<string>(type: "text", nullable: false),
                    AppUserId = table.Column<int>(type: "integer", nullable: false),
                    ImageSteps_AllowUpscale = table.Column<bool>(type: "boolean", nullable: false),
                    ImageSteps_AutoContrast = table.Column<bool>(type: "boolean", nullable: false),
                    ImageSteps_BlackLevel = table.Column<bool>(type: "boolean", nullable: false),
                    ImageSteps_CropMargins = table.Column<int>(type: "integer", nullable: false),
                    ImageSteps_Gamma = table.Column<float>(type: "real", nullable: true),
                    ImageSteps_Quality = table.Column<int>(type: "integer", nullable: false),
                    ImageSteps_Spreads = table.Column<int>(type: "integer", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_KoboDeviceProfile", x => x.Id);
                    table.ForeignKey(
                        name: "FK_KoboDeviceProfile_AspNetUsers_AppUserId",
                        column: x => x.AppUserId,
                        principalTable: "AspNetUsers",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "IX_KoboDeviceProfile_AppUserId_KoboDeviceId",
                table: "KoboDeviceProfile",
                columns: new[] { "AppUserId", "KoboDeviceId" },
                unique: true);

            migrationBuilder.AlterColumn<string>(
                name: "ScanInfo",
                table: "Library",
                type: "TEXT",
                nullable: false,
                defaultValue: "{\"Normal\":null,\"Forced\":null,\"LastOutcome\":null,\"LastOutcomeAtUtc\":null}",
                oldClrType: typeof(string),
                oldType: "TEXT",
                oldDefaultValue: "{\"Normal\":null,\"Forced\":null}");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AlterColumn<string>(
                name: "ScanInfo",
                table: "Library",
                type: "TEXT",
                nullable: false,
                defaultValue: "{\"Normal\":null,\"Forced\":null}",
                oldClrType: typeof(string),
                oldType: "TEXT",
                oldDefaultValue: "{\"Normal\":null,\"Forced\":null,\"LastOutcome\":null,\"LastOutcomeAtUtc\":null}");

            migrationBuilder.DropTable(
                name: "KoboDeviceProfile");

            migrationBuilder.DropForeignKey(
                name: "FK_KoboSyncPoints_ClientDevice_ClientDeviceId",
                table: "KoboSyncPoints");

            migrationBuilder.DropIndex(
                name: "IX_KoboSyncPoints_ClientDeviceId",
                table: "KoboSyncPoints");

            migrationBuilder.DropColumn(
                name: "Provider",
                table: "ScrobbleError");

            migrationBuilder.DropColumn(
                name: "ChapterPositions",
                table: "KoboSyncPoints");

            migrationBuilder.DropColumn(
                name: "ClientDeviceId",
                table: "KoboSyncPoints");

            migrationBuilder.DropColumn(
                name: "OnDeckIds",
                table: "KoboSyncPoints");

            migrationBuilder.Sql("""
                ALTER TABLE "KoboSyncPoints"
                    ALTER COLUMN "RemovedChapterIds" DROP NOT NULL,
                    ALTER COLUMN "KoboDeviceId" DROP NOT NULL,
                    ALTER COLUMN "ChapterIds" DROP NOT NULL,
                    ALTER COLUMN "CollectionsIds" DROP NOT NULL,
                    ALTER COLUMN "ReadingListsIds" DROP NOT NULL;
                """);

            migrationBuilder.AlterColumn<string>(
                name: "KoboSyncPreferences",
                table: "AppUserPreferences",
                type: "TEXT",
                nullable: true,
                defaultValue: "{\"SyncItemLimit\":100,\"ForwardToKoboStore\":true,\"LibrarySyncEnabled\":false,\"SyncLibraries\":[],\"ReadingListSyncEnabled\":false,\"SyncReadingLists\":[],\"CollectionSyncEnabled\":false,\"SyncCollections\":[],\"ManagedCollection\":0,\"HasManagedCollection\":false}",
                oldClrType: typeof(string),
                oldType: "TEXT",
                oldNullable: true,
                oldDefaultValue: "{\"SyncItemLimit\":100,\"ForwardToKoboStore\":true,\"CreateOnDeckCollection\":true,\"LibrarySyncEnabled\":false,\"SyncLibraries\":[],\"ReadingListSyncEnabled\":false,\"SyncReadingLists\":[],\"CollectionSyncEnabled\":false,\"SyncCollections\":[],\"ManagedCollection\":0,\"HasManagedCollection\":false}");
        }
    }
}
