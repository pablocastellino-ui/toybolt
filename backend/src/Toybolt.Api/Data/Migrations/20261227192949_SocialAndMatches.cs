using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Toybolt.Api.Data.Migrations;

/// <inheritdoc />
public partial class _20261227192949_SocialAndMatches : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.AddColumn<string>(
            name: "friend_code",
            table: "players",
            type: "text",
            nullable: true);

        // Los jugadores existentes reciben un código: 8 símbolos tomados de bytes aleatorios de un UUID
        // (se saltan los que llevan versión y variante).
        migrationBuilder.Sql("""
            UPDATE players SET friend_code = (
                SELECT string_agg(substr('23456789ABCDEFGHJKLMNPQRSTUVWXYZ', 1 + get_byte(r.bytes, i) % 32, 1), '')
                FROM (SELECT uuid_send(gen_random_uuid()) AS bytes WHERE players.id IS NOT NULL) AS r,
                    unnest(ARRAY[0, 1, 2, 3, 4, 5, 9, 10]) AS i);
            """);

        migrationBuilder.AlterColumn<string>(
            name: "friend_code",
            table: "players",
            type: "text",
            nullable: false,
            oldClrType: typeof(string),
            oldType: "text",
            oldNullable: true);

        migrationBuilder.CreateTable(
            name: "blocks",
            columns: table => new
            {
                player_id = table.Column<Guid>(type: "uuid", nullable: false),
                blocked_id = table.Column<Guid>(type: "uuid", nullable: false),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_blocks", x => new { x.player_id, x.blocked_id });
                table.ForeignKey(
                    name: "FK_blocks_players_blocked_id",
                    column: x => x.blocked_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "FK_blocks_players_player_id",
                    column: x => x.player_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "chat_messages",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                group_id = table.Column<Guid>(type: "uuid", nullable: false),
                player_id = table.Column<Guid>(type: "uuid", nullable: false),
                text = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                sent_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_chat_messages", x => x.id);
                table.ForeignKey(
                    name: "FK_chat_messages_players_player_id",
                    column: x => x.player_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "friendships",
            columns: table => new
            {
                low_id = table.Column<Guid>(type: "uuid", nullable: false),
                high_id = table.Column<Guid>(type: "uuid", nullable: false),
                requester_id = table.Column<Guid>(type: "uuid", nullable: false),
                accepted = table.Column<bool>(type: "boolean", nullable: false),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_friendships", x => new { x.low_id, x.high_id });
                table.ForeignKey(
                    name: "FK_friendships_players_high_id",
                    column: x => x.high_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "FK_friendships_players_low_id",
                    column: x => x.low_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "groups",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                leader_id = table.Column<Guid>(type: "uuid", nullable: false),
                code = table.Column<string>(type: "text", nullable: true),
                privacy = table.Column<string>(type: "text", nullable: false),
                mode = table.Column<string>(type: "text", nullable: false),
                category = table.Column<string>(type: "text", nullable: false),
                track = table.Column<string>(type: "text", nullable: false),
                laps = table.Column<int>(type: "integer", nullable: false),
                participants = table.Column<int>(type: "integer", nullable: false),
                protocol = table.Column<int>(type: "integer", nullable: false),
                revision = table.Column<long>(type: "bigint", nullable: false),
                state = table.Column<string>(type: "text", nullable: false),
                search_started_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                pending_match_id = table.Column<Guid>(type: "uuid", nullable: true),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_groups", x => x.id);
                table.ForeignKey(
                    name: "FK_groups_players_leader_id",
                    column: x => x.leader_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "matches",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                mode = table.Column<string>(type: "text", nullable: false),
                category = table.Column<string>(type: "text", nullable: false),
                track = table.Column<string>(type: "text", nullable: false),
                laps = table.Column<int>(type: "integer", nullable: false),
                participants = table.Column<int>(type: "integer", nullable: false),
                protocol = table.Column<int>(type: "integer", nullable: false),
                status = table.Column<string>(type: "text", nullable: false),
                host = table.Column<string>(type: "text", nullable: true),
                port = table.Column<int>(type: "integer", nullable: false),
                certificate = table.Column<string>(type: "text", nullable: true),
                ticket_key = table.Column<byte[]>(type: "bytea", nullable: true),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                started_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                ended_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_matches", x => x.id);
            });

        migrationBuilder.CreateTable(
            name: "ratings",
            columns: table => new
            {
                player_id = table.Column<Guid>(type: "uuid", nullable: false),
                category = table.Column<string>(type: "text", nullable: false),
                mu = table.Column<double>(type: "double precision", nullable: false),
                sigma = table.Column<double>(type: "double precision", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_ratings", x => new { x.player_id, x.category });
                table.ForeignKey(
                    name: "FK_ratings_players_player_id",
                    column: x => x.player_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "reports",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                reporter_id = table.Column<Guid>(type: "uuid", nullable: false),
                target_id = table.Column<Guid>(type: "uuid", nullable: false),
                reason = table.Column<string>(type: "text", nullable: false),
                comment = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: true),
                match_id = table.Column<Guid>(type: "uuid", nullable: true),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_reports", x => x.id);
                table.ForeignKey(
                    name: "FK_reports_players_reporter_id",
                    column: x => x.reporter_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "FK_reports_players_target_id",
                    column: x => x.target_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "group_invites",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                group_id = table.Column<Guid>(type: "uuid", nullable: false),
                from_id = table.Column<Guid>(type: "uuid", nullable: false),
                to_id = table.Column<Guid>(type: "uuid", nullable: true),
                token_hash = table.Column<string>(type: "text", nullable: true),
                expires_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_group_invites", x => x.id);
                table.ForeignKey(
                    name: "FK_group_invites_groups_group_id",
                    column: x => x.group_id,
                    principalTable: "groups",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "FK_group_invites_players_from_id",
                    column: x => x.from_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "FK_group_invites_players_to_id",
                    column: x => x.to_id,
                    principalTable: "players",
                    principalColumn: "id");
            });

        migrationBuilder.CreateTable(
            name: "group_members",
            columns: table => new
            {
                player_id = table.Column<Guid>(type: "uuid", nullable: false),
                group_id = table.Column<Guid>(type: "uuid", nullable: false),
                ready = table.Column<bool>(type: "boolean", nullable: false),
                joined_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_group_members", x => x.player_id);
                table.ForeignKey(
                    name: "FK_group_members_groups_group_id",
                    column: x => x.group_id,
                    principalTable: "groups",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "FK_group_members_players_player_id",
                    column: x => x.player_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "match_players",
            columns: table => new
            {
                match_id = table.Column<Guid>(type: "uuid", nullable: false),
                player_id = table.Column<Guid>(type: "uuid", nullable: false),
                seat = table.Column<int>(type: "integer", nullable: false),
                active = table.Column<bool>(type: "boolean", nullable: false),
                status = table.Column<string>(type: "text", nullable: true),
                position = table.Column<int>(type: "integer", nullable: true),
                finish_tick = table.Column<int>(type: "integer", nullable: true),
                gone_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_match_players", x => new { x.match_id, x.player_id });
                table.ForeignKey(
                    name: "FK_match_players_matches_match_id",
                    column: x => x.match_id,
                    principalTable: "matches",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "FK_match_players_players_player_id",
                    column: x => x.player_id,
                    principalTable: "players",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateIndex(
            name: "IX_players_friend_code",
            table: "players",
            column: "friend_code",
            unique: true);

        migrationBuilder.CreateIndex(
            name: "IX_blocks_blocked_id",
            table: "blocks",
            column: "blocked_id");

        migrationBuilder.CreateIndex(
            name: "IX_chat_messages_player_id",
            table: "chat_messages",
            column: "player_id");

        migrationBuilder.CreateIndex(
            name: "IX_chat_messages_sent_at",
            table: "chat_messages",
            column: "sent_at");

        migrationBuilder.CreateIndex(
            name: "IX_friendships_high_id",
            table: "friendships",
            column: "high_id");

        migrationBuilder.CreateIndex(
            name: "IX_group_invites_expires_at",
            table: "group_invites",
            column: "expires_at");

        migrationBuilder.CreateIndex(
            name: "IX_group_invites_from_id",
            table: "group_invites",
            column: "from_id");

        migrationBuilder.CreateIndex(
            name: "IX_group_invites_group_id_to_id",
            table: "group_invites",
            columns: new[] { "group_id", "to_id" },
            unique: true);

        migrationBuilder.CreateIndex(
            name: "IX_group_invites_to_id",
            table: "group_invites",
            column: "to_id");

        migrationBuilder.CreateIndex(
            name: "IX_group_invites_token_hash",
            table: "group_invites",
            column: "token_hash",
            unique: true);

        migrationBuilder.CreateIndex(
            name: "IX_group_members_group_id",
            table: "group_members",
            column: "group_id");

        migrationBuilder.CreateIndex(
            name: "IX_groups_code",
            table: "groups",
            column: "code",
            unique: true);

        migrationBuilder.CreateIndex(
            name: "IX_groups_leader_id",
            table: "groups",
            column: "leader_id");

        migrationBuilder.CreateIndex(
            name: "IX_groups_pending_match_id",
            table: "groups",
            column: "pending_match_id");

        migrationBuilder.CreateIndex(
            name: "IX_groups_state",
            table: "groups",
            column: "state");

        migrationBuilder.CreateIndex(
            name: "ix_match_players_active",
            table: "match_players",
            column: "player_id",
            unique: true,
            filter: "active");

        migrationBuilder.CreateIndex(
            name: "IX_match_players_match_id_seat",
            table: "match_players",
            columns: new[] { "match_id", "seat" },
            unique: true);

        migrationBuilder.CreateIndex(
            name: "IX_match_players_player_id_gone_at",
            table: "match_players",
            columns: new[] { "player_id", "gone_at" });

        migrationBuilder.CreateIndex(
            name: "IX_matches_status",
            table: "matches",
            column: "status");

        migrationBuilder.CreateIndex(
            name: "IX_reports_reporter_id",
            table: "reports",
            column: "reporter_id");

        migrationBuilder.CreateIndex(
            name: "IX_reports_target_id",
            table: "reports",
            column: "target_id");
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(
            name: "blocks");

        migrationBuilder.DropTable(
            name: "chat_messages");

        migrationBuilder.DropTable(
            name: "friendships");

        migrationBuilder.DropTable(
            name: "group_invites");

        migrationBuilder.DropTable(
            name: "group_members");

        migrationBuilder.DropTable(
            name: "match_players");

        migrationBuilder.DropTable(
            name: "ratings");

        migrationBuilder.DropTable(
            name: "reports");

        migrationBuilder.DropTable(
            name: "groups");

        migrationBuilder.DropTable(
            name: "matches");

        migrationBuilder.DropIndex(
            name: "IX_players_friend_code",
            table: "players");

        migrationBuilder.DropColumn(
            name: "friend_code",
            table: "players");
    }
}
