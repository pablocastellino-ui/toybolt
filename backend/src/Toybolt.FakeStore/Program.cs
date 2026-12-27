using System.Security.Cryptography;
using System.Text;
using Toybolt.FakeStore;

var builder = WebApplication.CreateBuilder(args);

if (builder.Environment.IsProduction())
    throw new InvalidOperationException("La tienda de prueba no puede arrancar en Production.");
builder.WebHost.UseUrls(LoopbackGuard.Urls(builder.Configuration));

if (builder.Configuration["Stores:Fake:PublisherKey"] is not { Length: > 0 } publisherKey)
    throw new InvalidOperationException("Falta la configuración obligatoria 'Stores:Fake:PublisherKey'.");
var publisherHash = SHA256.HashData(Encoding.UTF8.GetBytes(publisherKey));

builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddSingleton<StoreState>();

var app = builder.Build();

static IResult Error(int status, string code, string message) =>
    Results.Json(new { error = new { code, message } }, statusCode: status);
static IResult InvalidRequest() => Error(400, "invalid_request", "El pedido no es válido.");
static IResult UserNotFound() => Error(404, "user_not_found", "El usuario no existe.");
static IResult TransactionNotFound() => Error(404, "transaction_not_found", "La transacción no existe.");
static IResult InvalidState() => Error(409, "invalid_state", "La transacción no admite esa operación.");
static object Web(Transaction t) => new { t.Id, t.OrderId, t.Status };

// Autenticación: clave de publicador en /web, token de sesión en /sdk.
app.Use(async (context, next) =>
{
    var path = context.Request.Path;
    if (path.StartsWithSegments("/web"))
    {
        var given = SHA256.HashData(Encoding.UTF8.GetBytes(context.Request.Headers["X-Publisher-Key"].ToString()));
        if (!CryptographicOperations.FixedTimeEquals(given, publisherHash))
        {
            await Error(401, "invalid_publisher_key", "Clave de publicador incorrecta.").ExecuteAsync(context);
            return;
        }
    }
    else if (path.StartsWithSegments("/sdk") && !path.StartsWithSegments("/sdk/login"))
    {
        var state = context.RequestServices.GetRequiredService<StoreState>();
        var header = context.Request.Headers.Authorization.ToString();
        User? user = null;
        if (header.StartsWith("Bearer ", StringComparison.Ordinal))
        {
            lock (state.Gate)
                user = state.Authenticate(header["Bearer ".Length..]);
        }

        if (user is null)
        {
            await Error(401, "unauthorized", "Hace falta iniciar sesión en la tienda.").ExecuteAsync(context);
            return;
        }

        context.Items[typeof(User)] = user;
    }

    await next(context);
});

static User Me(HttpContext context) => (User)context.Items[typeof(User)]!;

var sdk = app.MapGroup("/sdk");

sdk.MapPost("/login", (LoginBody body, StoreState state) =>
{
    if (StoreState.FindUser(body.User) is not { } user)
        return UserNotFound();
    lock (state.Gate)
        return Results.Ok(new { sdkToken = state.SignIn(user), userId = user.Id, user.DisplayName });
});

sdk.MapPost("/ticket", (HttpContext context, StoreState state) =>
{
    lock (state.Gate)
        return Results.Ok(new { ticket = state.IssueTicket(Me(context)) });
});

sdk.MapGet("/friends", (HttpContext context, StoreState state) =>
{
    var me = Me(context);
    lock (state.Gate)
    {
        var friends = StoreState.Users
            .Where(user => user.Id != me.Id)
            .Select(user => new { userId = user.Id, user.DisplayName, online = state.IsOnline(user.Id) })
            .ToList();
        return Results.Ok(new { friends });
    }
});

sdk.MapPost("/invites", (InviteBody body, HttpContext context, StoreState state) =>
{
    if (string.IsNullOrEmpty(body.Connect) || body.Connect.Length > 256)
        return InvalidRequest();
    if (StoreState.FindUser(body.ToUserId) is not { } to)
        return UserNotFound();
    lock (state.Gate)
        return Results.Json(new { id = state.AddInvite(Me(context), to, body.Connect).Id }, statusCode: 201);
});

sdk.MapGet("/invites", (HttpContext context, StoreState state) =>
{
    lock (state.Gate)
    {
        var invites = state.InvitesFor(Me(context))
            .Select(invite => new
            {
                invite.Id,
                invite.FromUserId,
                fromDisplayName = StoreState.FindUser(invite.FromUserId)!.DisplayName,
                invite.Connect,
            })
            .ToList();
        return Results.Ok(new { invites });
    }
});

sdk.MapDelete("/invites/{id}", (string id, HttpContext context, StoreState state) =>
{
    lock (state.Gate)
        state.RemoveInvite(Me(context), id);
    return Results.NoContent();
});

sdk.MapGet("/transactions/{id}", (string id, HttpContext context, StoreState state) =>
{
    var me = Me(context);
    lock (state.Gate)
    {
        var t = state.Transactions.Values.FirstOrDefault(x => x.Id == id && x.UserId == me.Id);
        return t is null
            ? TransactionNotFound()
            : Results.Ok(new { t.Id, t.ProductName, t.AmountMinor, t.Currency, t.Status });
    }
});

// El jugador solo decide sobre una transacción pendiente.
void MapDecision(string action, string result) =>
    sdk.MapPost($"/transactions/{{id}}/{action}", (string id, HttpContext context, StoreState state) =>
    {
        var me = Me(context);
        lock (state.Gate)
        {
            var t = state.Transactions.Values.FirstOrDefault(x => x.Id == id && x.UserId == me.Id);
            if (t is null)
                return TransactionNotFound();
            if (t.Status != "pending")
                return InvalidState();
            t.Status = result;
            return Results.NoContent();
        }
    });

MapDecision("authorize", "authorized");
MapDecision("cancel", "cancelled");

var web = app.MapGroup("/web");

web.MapPost("/tickets/verify", (TicketBody body, StoreState state) =>
{
    lock (state.Gate)
    {
        return state.ConsumeTicket(body.Ticket ?? "") is { } user
            ? Results.Ok(new { userId = user.Id, user.DisplayName })
            : Error(401, "invalid_ticket", "El ticket no es válido.");
    }
});

web.MapPost("/transactions", (TransactionBody body, StoreState state) =>
{
    if (body.OrderId == Guid.Empty || string.IsNullOrEmpty(body.ProductId) || string.IsNullOrEmpty(body.ProductName)
        || body.AmountMinor <= 0 || string.IsNullOrEmpty(body.Currency))
        return InvalidRequest();
    if (StoreState.FindUser(body.UserId) is not { } user)
        return UserNotFound();
    lock (state.Gate)
    {
        if (!state.Transactions.TryGetValue(body.OrderId, out var t))
        {
            t = new Transaction
            {
                Id = Guid.NewGuid().ToString(),
                OrderId = body.OrderId,
                UserId = user.Id,
                ProductName = body.ProductName,
                AmountMinor = body.AmountMinor,
                Currency = body.Currency,
            };
            state.Transactions.Add(t.OrderId, t);
        }

        return Results.Ok(Web(t));
    }
});

web.MapGet("/transactions/by-order/{orderId:guid}", (Guid orderId, StoreState state) =>
{
    lock (state.Gate)
        return state.Transactions.TryGetValue(orderId, out var t) ? Results.Ok(Web(t)) : TransactionNotFound();
});

// Cambio de estado hecho por el publicador; repetirlo ya aplicado no cambia nada.
void MapTransition(string action, string from, string to) =>
    web.MapPost($"/transactions/by-order/{{orderId:guid}}/{action}", (Guid orderId, StoreState state) =>
    {
        lock (state.Gate)
        {
            if (!state.Transactions.TryGetValue(orderId, out var t))
                return TransactionNotFound();
            if (t.Status != from && t.Status != to)
                return InvalidState();
            t.Status = to;
            return Results.Ok(Web(t));
        }
    });

MapTransition("finalize", "authorized", "completed");
MapTransition("refund", "completed", "refunded");

web.MapGet("/refunds", (StoreState state) =>
{
    lock (state.Gate)
    {
        var orderIds = state.Transactions.Values.Where(t => t.Status == "refunded").Select(t => t.OrderId).ToList();
        return Results.Ok(new { orderIds });
    }
});

app.Run();

internal sealed record LoginBody(string? User);

internal sealed record InviteBody(string? ToUserId, string? Connect);

internal sealed record TicketBody(string? Ticket);

internal sealed record TransactionBody(
    Guid OrderId, string? UserId, string? ProductId, string? ProductName, int AmountMinor, string? Currency);
