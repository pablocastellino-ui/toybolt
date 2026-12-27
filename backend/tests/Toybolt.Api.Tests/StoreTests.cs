using System.Net;
using Microsoft.EntityFrameworkCore;
using Toybolt.Domain;

namespace Toybolt.Api.Tests;

public sealed class StoreTests
{
    private static bool IsCreate(HttpRequestMessage r) => r.RequestUri!.AbsolutePath == "/web/transactions";

    private static bool IsFinalize(HttpRequestMessage r) => r.RequestUri!.AbsolutePath.EndsWith("/finalize");

    [Fact]
    public async Task FullPurchaseDeliversTheItem()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();

        var order = (await player.OrderAsync(TestApp.Star, "k1")).Expect(HttpStatusCode.Created);
        Assert.Equal("created", order.Text("status"));
        Assert.Equal(199, order.Body.GetProperty("amountMinor").GetInt32());
        await player.DecideAsync(order);
        var confirmed = await player.ConfirmAsync(order);

        Assert.Equal("delivered", confirmed.Text("status"));
        Assert.False(confirmed.Body.GetProperty("noticePending").GetBoolean());
        Assert.Equal(1, await player.ItemCountAsync());
        var products = (await player.GetAsync("store")).Body.GetProperty("products");
        Assert.Equal([true, false], products.EnumerateArray().Select(p => p.GetProperty("owned").GetBoolean()));
    }

    [Fact]
    public async Task ConfirmWithoutAuthorizationDoesNotDeliver()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();
        var order = await player.OrderAsync(TestApp.Star, "k1");

        var confirmed = await player.ConfirmAsync(order);

        Assert.Equal("created", confirmed.Text("status"));
        Assert.Equal(0, await player.ItemCountAsync());
    }

    [Fact]
    public async Task RepeatedAndSimultaneousConfirmDeliverOnce()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();
        var order = await player.OrderAsync(TestApp.Star, "k1");
        await player.DecideAsync(order);

        var replies = await Task.WhenAll(Enumerable.Range(0, 6).Select(_ => player.ConfirmAsync(order)));
        replies = [.. replies, await player.ConfirmAsync(order)];

        Assert.All(replies, r => Assert.Equal("delivered", r.Text("status")));
        Assert.Equal(1, await app.QueryAsync(db => db.Inventory.CountAsync()));
    }

    [Fact]
    public async Task IdempotencyKeyReturnsTheSameOrderAndRejectsAnotherProduct()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();

        var first = (await player.OrderAsync(TestApp.Star, "k1")).Expect(HttpStatusCode.Created);
        var repeated = (await player.OrderAsync(TestApp.Star, "k1")).Expect(HttpStatusCode.OK);
        var otherKey = (await player.OrderAsync(TestApp.Star, "k2")).Expect(HttpStatusCode.OK);
        var conflict = (await player.OrderAsync(TestApp.Bubbles, "k1")).Expect(HttpStatusCode.Conflict);

        Assert.Equal(first.Text("id"), repeated.Text("id"));
        Assert.Equal(first.Text("id"), otherKey.Text("id"));
        Assert.Equal("idempotency_conflict", conflict.ErrorCode);
    }

    [Fact]
    public async Task SimultaneousOrdersCreateOne()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();

        var replies = await Task.WhenAll(
            Enumerable.Range(0, 6).Select(i => player.OrderAsync(TestApp.Star, $"k{i}")));

        Assert.Single(replies, r => r.Status == HttpStatusCode.Created);
        Assert.Single(replies.Select(r => r.Text("id")).Distinct());
        Assert.Equal(1, await app.QueryAsync(db => db.Orders.CountAsync()));
    }

    [Fact]
    public async Task OwnedUnknownAndMalformedOrdersAreRejected()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();
        await player.BuyAsync();

        Assert.Equal("already_owned", (await player.OrderAsync(TestApp.Star, "new")).Expect(HttpStatusCode.Conflict).ErrorCode);
        Assert.Equal("product_not_found", (await player.OrderAsync("nada", "k")).Expect(HttpStatusCode.NotFound).ErrorCode);
        var longKey = await player.OrderAsync(TestApp.Bubbles, new string('a', 65));
        Assert.Equal("invalid_request", longKey.Expect(HttpStatusCode.BadRequest).ErrorCode);
        var badBody = await app.Api.CallAsync(HttpMethod.Post, "/v1/store/orders", "texto", player.AccessToken);
        Assert.Equal("invalid_request", badBody.Expect(HttpStatusCode.BadRequest).ErrorCode);
    }

    [Fact]
    public async Task ForeignOrdersAreNotFound()
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.SignInAsync();
        var beto = await app.SignInAsync("beto");
        var order = await ana.OrderAsync(TestApp.Star, "k1");

        foreach (var action in new[] { "confirm", "acknowledge" })
        {
            var reply = (await beto.PostAsync($"store/orders/{order.Text("id")}/{action}")).Expect(HttpStatusCode.NotFound);
            Assert.Equal("order_not_found", reply.ErrorCode);
        }
    }

    [Fact]
    public async Task OrderStaysOpenWhenTheStoreFailsAndTheSameKeyCompletesIt()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();

        app.Faults.LoseResponse = IsCreate;
        var failed = (await player.OrderAsync(TestApp.Star, "k1")).Expect(HttpStatusCode.ServiceUnavailable);
        Assert.Equal("store_unavailable", failed.ErrorCode);
        app.Faults.LoseResponse = _ => false;
        var order = (await player.OrderAsync(TestApp.Star, "k1")).Expect(HttpStatusCode.OK);

        await player.DecideAsync(order);
        Assert.Equal("delivered", (await player.ConfirmAsync(order)).Text("status"));
    }

    [Fact]
    public async Task PurchaseInterruptedAfterAuthorizingIsRecoveredAtLogin()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();
        await player.DecideAsync(await player.OrderAsync(TestApp.Star, "k1"));

        var again = await app.SignInAsync();

        Assert.Equal("delivered", (await again.OnlyOrderAsync()).GetProperty("status").GetString());
        Assert.Equal(1, await again.ItemCountAsync());
    }

    [Fact]
    public async Task BackgroundWorkerRecoversAnInterruptedPurchase()
    {
        await using var app = await TestApp.StartAsync(new() { ["Reconciliation:IntervalSeconds"] = "60" });
        var player = await app.SignInAsync();
        await player.DecideAsync(await player.OrderAsync(TestApp.Star, "k1"));

        app.Clock.Advance(TimeSpan.FromSeconds(60));

        // El trabajo corre en otro hilo: se espera a que termine, no a que pase el tiempo.
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(10));
        while (await player.ItemCountAsync() == 0)
            await Task.Delay(20, timeout.Token);
        Assert.Equal("delivered", (await player.OnlyOrderAsync()).GetProperty("status").GetString());
    }

    [Fact]
    public async Task FailureAfterChargingIsDeliveredLater()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();
        var order = await player.OrderAsync(TestApp.Star, "k1");
        await player.DecideAsync(order);

        app.Faults.LoseResponse = IsFinalize;
        (await player.PostAsync($"store/orders/{order.Text("id")}/confirm")).Expect(HttpStatusCode.ServiceUnavailable);
        Assert.Equal(0, await player.ItemCountAsync());
        app.Faults.LoseResponse = _ => false;

        Assert.Equal("delivered", (await player.ConfirmAsync(order)).Text("status"));
        Assert.Equal(1, await player.ItemCountAsync());
    }

    [Fact]
    public async Task PaidOrderWithoutDeliveryIsRecovered()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();
        var order = await player.OrderAsync(TestApp.Star, "k1");
        await app.QueryAsync(db => db.Orders.ExecuteUpdateAsync(s => s.SetProperty(o => o.Status, OrderStatus.Paid)));

        var again = await app.SignInAsync();
        // La tienda la sigue viendo pendiente: no se toca hasta que la dé por cobrada.
        Assert.Equal("paid", (await again.OnlyOrderAsync()).GetProperty("status").GetString());

        await player.DecideAsync(order);
        await app.WebAsync(HttpMethod.Post, $"transactions/by-order/{order.Text("id")}/finalize");
        Assert.Equal("delivered", (await player.ConfirmAsync(order)).Text("status"));
    }

    [Fact]
    public async Task CancelledPurchaseAllowsANewOrder()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();
        var order = await player.OrderAsync(TestApp.Star, "k1");
        await player.DecideAsync(order, "cancel");

        Assert.Equal("cancelled", (await player.ConfirmAsync(order)).Text("status"));
        Assert.Equal(0, await player.ItemCountAsync());
        (await player.OrderAsync(TestApp.Star, "k2")).Expect(HttpStatusCode.Created);
    }

    [Fact]
    public async Task UnknownTransactionFailsOnlyAfterTenMinutes()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();
        app.Faults.Down = IsCreate;
        (await player.OrderAsync(TestApp.Star, "k1")).Expect(HttpStatusCode.ServiceUnavailable);
        app.Faults.Down = _ => false;

        var recent = await app.SignInAsync();
        Assert.Equal("created", (await recent.OnlyOrderAsync()).GetProperty("status").GetString());
        app.Clock.Advance(TimeSpan.FromMinutes(11));
        var later = await app.SignInAsync();
        Assert.Equal("failed", (await later.OnlyOrderAsync()).GetProperty("status").GetString());
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task RefundRevokesTheItemAndLeavesANotice(bool delivered)
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();
        var order = await player.OrderAsync(TestApp.Star, "k1");
        await player.DecideAsync(order);
        if (delivered)
            await player.ConfirmAsync(order);
        else
            await app.WebAsync(HttpMethod.Post, $"transactions/by-order/{order.Text("id")}/finalize");
        (await app.WebAsync(HttpMethod.Post, $"transactions/by-order/{order.Text("id")}/refund")).Expect(HttpStatusCode.OK);

        await app.SignInAsync();
        var again = await app.SignInAsync();

        var refunded = await again.OnlyOrderAsync();
        Assert.Equal("refunded", refunded.GetProperty("status").GetString());
        Assert.True(refunded.GetProperty("noticePending").GetBoolean());
        Assert.Equal(0, await again.ItemCountAsync());

        (await again.PostAsync($"store/orders/{order.Text("id")}/acknowledge")).Expect(HttpStatusCode.NoContent);
        Assert.False((await again.OnlyOrderAsync()).GetProperty("noticePending").GetBoolean());
        (await again.OrderAsync(TestApp.Star, "k2")).Expect(HttpStatusCode.Created);
    }

    [Fact]
    public async Task StoreDownRejectsTicketLogin()
    {
        await using var app = await TestApp.StartAsync();
        var ticket = await app.TicketAsync(await app.SdkLoginAsync("ana"));
        app.Faults.Down = _ => true;

        var reply = (await app.LoginWithAsync(ticket)).Expect(HttpStatusCode.ServiceUnavailable);

        Assert.Equal("store_unavailable", reply.ErrorCode);
    }

    [Fact]
    public async Task FailedReconciliationDoesNotBlockLogin()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();
        await player.DecideAsync(await player.OrderAsync(TestApp.Star, "k1"));
        await player.DecideAsync(await player.OrderAsync(TestApp.Bubbles, "k2"));
        var broken = (await player.OrderAsync(TestApp.Star, "k1")).Text("id");

        app.Faults.Down = r => r.RequestUri!.AbsolutePath.Contains(broken) || r.RequestUri.AbsolutePath == "/web/refunds";
        var again = await app.SignInAsync();

        // La orden con fallo queda abierta y la otra se entrega igual.
        Assert.Equal(1, await again.ItemCountAsync());
    }
}
