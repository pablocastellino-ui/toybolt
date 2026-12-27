using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace Toybolt.Api.Social;

/// <summary>
/// Compara palabras enteras, así una palabra inocente que contiene otra no se marca. Ignora
/// mayúsculas, acentos, sustituciones comunes (0, 1, 3, 4, 5, 7, @, $, !) y letras estiradas.
/// </summary>
public static partial class LanguageFilter
{
    private static readonly HashSet<string> Banned = Load();

    public static bool IsClean(string text) => Mask(text) == text;

    /// <summary>Cambia cada palabra filtrada por asteriscos.</summary>
    public static string Mask(string text) => Word().Replace(text, match =>
    {
        var word = match.Value.TrimEnd('!');
        return IsBanned(word) ? new string('*', word.Length) + match.Value[word.Length..] : match.Value;
    });

    private static bool IsBanned(string word)
    {
        // Sin ninguna letra es un número, no una sustitución.
        if (!word.Any(char.IsLetter))
            return false;
        var plain = Normalize(word);
        return Banned.Contains(plain)
            || Banned.Contains(Stretched().Replace(plain, "$1"))
            || Banned.Contains(Stretched().Replace(plain, "$1$1"));
    }

    private static string Normalize(string word)
    {
        var result = new StringBuilder(word.Length);
        foreach (var character in word.ToLowerInvariant().Normalize(NormalizationForm.FormC))
        {
            var letter = character == 'ñ' ? character : character.ToString().Normalize(NormalizationForm.FormD)
                .FirstOrDefault(c => CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark);
            result.Append(letter switch
            {
                '0' => 'o',
                '1' or '!' => 'i',
                '3' => 'e',
                '4' or '@' => 'a',
                '5' or '$' => 's',
                '7' => 't',
                _ => letter,
            });
        }

        return result.ToString();
    }

    private static HashSet<string> Load()
    {
        using var stream = typeof(LanguageFilter).Assembly.GetManifestResourceStream("words.txt")
            ?? throw new InvalidOperationException("Falta la lista de palabras.");
        using var reader = new StreamReader(stream, Encoding.UTF8);
        return reader.ReadToEnd()
            .Split('\n', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries)
            .Where(line => line[0] != '#')
            .ToHashSet(StringComparer.Ordinal);
    }

    [GeneratedRegex(@"[\p{L}\p{M}\p{Nd}@$!]+")]
    private static partial Regex Word();

    [GeneratedRegex(@"(.)\1{2,}")]
    private static partial Regex Stretched();
}

public static class Names
{
    public const int MaxLength = 24;

    /// <summary>Sin caracteres de control ni de dirección.</summary>
    public static string Clean(string text) => string.Concat(text.EnumerateRunes()
        .Where(rune => Rune.GetUnicodeCategory(rune) is not (UnicodeCategory.Control or UnicodeCategory.Format
            or UnicodeCategory.LineSeparator or UnicodeCategory.ParagraphSeparator or UnicodeCategory.Surrogate
            or UnicodeCategory.PrivateUse or UnicodeCategory.OtherNotAssigned))
        .Select(rune => rune.ToString())).Trim();

    public static string Visible(string name)
    {
        var clean = Clean(name);
        if (clean.Length > MaxLength)
            clean = clean[..(char.IsHighSurrogate(clean[MaxLength - 1]) ? MaxLength - 1 : MaxLength)].TrimEnd();
        return clean.Length > 0 && LanguageFilter.IsClean(clean) ? clean : "Jugador-" + Codes.New(4);
    }
}
