using System.Buffers.Binary;
using System.Security.Cryptography;

namespace Toybolt.Api.Matches;

/// <summary>Pase de 37 bytes: asiento, vencimiento (u32 LE, segundos Unix) y HMAC-SHA256.</summary>
public static class Tickets
{
    public static readonly TimeSpan Lifetime = TimeSpan.FromMinutes(2);

    public static byte[] Create(byte[] key, Guid matchId, byte seat, uint expires)
    {
        ReadOnlySpan<byte> label = "toybolt-ticket-v1"u8;
        var message = new byte[label.Length + 16 + 5];
        label.CopyTo(message);
        // Los bytes del UUID en el orden en que se escribe.
        matchId.TryWriteBytes(message.AsSpan(label.Length), bigEndian: true, out _);
        message[label.Length + 16] = seat;
        BinaryPrimitives.WriteUInt32LittleEndian(message.AsSpan(label.Length + 17), expires);

        var ticket = new byte[37];
        message.AsSpan(label.Length + 16).CopyTo(ticket);
        HMACSHA256.HashData(key, message, ticket.AsSpan(5));
        return ticket;
    }
}
