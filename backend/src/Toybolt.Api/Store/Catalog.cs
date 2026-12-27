namespace Toybolt.Api.Store;

public sealed record Product(string Id, string Name, string Description, int AmountMinor, string Currency);

/// <summary>Cosméticos de prueba. El precio sale siempre de aquí, nunca del cliente.</summary>
public static class Catalog
{
    public static IReadOnlyList<Product> Products { get; } =
    [
        new("test_sticker_star", "Calcomanía estrella (prueba)",
            "Calcomanía de prueba con forma de estrella. No cambia estadísticas.", 199, "USD"),
        new("test_trail_bubbles", "Estela de burbujas (prueba)",
            "Estela de prueba con burbujas. No cambia estadísticas.", 299, "USD"),
    ];

    public static Product? Find(string id) => Products.FirstOrDefault(product => product.Id == id);
}
