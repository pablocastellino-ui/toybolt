using System.Security.Cryptography;

namespace Toybolt.Api.Social;

public static class Codes
{
    /// <summary>Sin 0, O, 1 ni I.</summary>
    public const string Alphabet = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ";

    /// <summary>Evita consultar la base con texto que no puede ser un código.</summary>
    public static bool IsCode(string text, int length) => text.Length == length && text.All(Alphabet.Contains);

    public static string New(int length) => RandomNumberGenerator.GetString(Alphabet, length);
}
