using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Toybolt.Api.Data.Migrations;

/// <inheritdoc />
public partial class _20261227185541_InitialCreate : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.CreateTable(
            name: "players",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                display_name = table.Column<string>(type: "text", nullable: false),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_players", x => x.id);
            });

        migrationBuilder.CreateTable(
            name: "identities",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                player_id = table.Column<Guid>(type: "uuid", nullable: false),
                provider = table.Column<string>(type: "text", nullable: false),
                external_id = table.Column<string>(type: "text", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_identities", x => x.id);
                table.ForeignKey(
                    name: "FK_identities_players_player_id",
                    column: x => x.player_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "orders",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                player_id = table.Column<Guid>(type: "uuid", nullable: false),
                provider = table.Column<string>(type: "text", nullable: false),
                product_id = table.Column<string>(type: "text", nullable: false),
                product_name = table.Column<string>(type: "text", nullable: false),
                amount_minor = table.Column<int>(type: "integer", nullable: false),
                currency = table.Column<string>(type: "text", nullable: false),
                idempotency_key = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                store_transaction_id = table.Column<string>(type: "text", nullable: true),
                status = table.Column<string>(type: "text", nullable: false),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                refund_acknowledged = table.Column<bool>(type: "boolean", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_orders", x => x.id);
                table.ForeignKey(
                    name: "FK_orders_players_player_id",
                    column: x => x.player_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "refresh_tokens",
            columns: table => new
            {
                hash = table.Column<string>(type: "text", nullable: false),
                family = table.Column<Guid>(type: "uuid", nullable: false),
                player_id = table.Column<Guid>(type: "uuid", nullable: false),
                provider = table.Column<string>(type: "text", nullable: false),
                expires_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                used_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                revoked_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_refresh_tokens", x => x.hash);
                table.ForeignKey(
                    name: "FK_refresh_tokens_players_player_id",
                    column: x => x.player_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "inventory",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                player_id = table.Column<Guid>(type: "uuid", nullable: false),
                product_id = table.Column<string>(type: "text", nullable: false),
                origin = table.Column<string>(type: "text", nullable: false),
                order_id = table.Column<Guid>(type: "uuid", nullable: false),
                granted_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                revoked_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_inventory", x => x.id);
                table.ForeignKey(
                    name: "FK_inventory_orders_order_id",
                    column: x => x.order_id,
                    principalTable: "orders",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "FK_inventory_players_player_id",
                    column: x => x.player_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateIndex(
            name: "IX_identities_player_id",
            table: "identities",
            column: "player_id");

        migrationBuilder.CreateIndex(
            name: "IX_identities_provider_external_id",
            table: "identities",
            columns: new[] { "provider", "external_id" },
            unique: true);

        migrationBuilder.CreateIndex(
            name: "IX_inventory_order_id",
            table: "inventory",
            column: "order_id");

        migrationBuilder.CreateIndex(
            name: "IX_inventory_player_id_product_id_origin_order_id",
            table: "inventory",
            columns: new[] { "player_id", "product_id", "origin", "order_id" },
            unique: true);

        migrationBuilder.CreateIndex(
            name: "ix_orders_open",
            table: "orders",
            columns: new[] { "player_id", "product_id" },
            unique: true,
            filter: "status IN ('created', 'authorized', 'paid')");

        migrationBuilder.CreateIndex(
            name: "IX_orders_player_id_idempotency_key",
            table: "orders",
            columns: new[] { "player_id", "idempotency_key" },
            unique: true);

        migrationBuilder.CreateIndex(
            name: "IX_orders_status",
            table: "orders",
            column: "status");

        migrationBuilder.CreateIndex(
            name: "IX_refresh_tokens_family",
            table: "refresh_tokens",
            column: "family");

        migrationBuilder.CreateIndex(
            name: "IX_refresh_tokens_player_id",
            table: "refresh_tokens",
            column: "player_id");
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(
            name: "identities");

        migrationBuilder.DropTable(
            name: "inventory");

        migrationBuilder.DropTable(
            name: "refresh_tokens");

        migrationBuilder.DropTable(
            name: "orders");

        migrationBuilder.DropTable(
            name: "players");
    }
}
