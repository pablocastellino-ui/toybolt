using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;

namespace Toybolt.GameHost;

/// <summary>
/// Certificado autofirmado de una sola carrera para DTLS. La clave privada solo llega a su proceso; el
/// certificado viaja a los jugadores por HTTPS y el cliente lo exige exacto.
/// </summary>
public sealed record MatchCertificate(string CertificatePem, string PrivateKeyPem)
{
    public const string Name = "toybolt-race";

    public static MatchCertificate Create()
    {
        using var key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        var request = new CertificateRequest($"CN={Name}", key, HashAlgorithmName.SHA256);
        var names = new SubjectAlternativeNameBuilder();
        names.AddDnsName(Name);
        request.CertificateExtensions.Add(names.Build());
        // Vigencia amplia: la clave dura lo que la carrera y un equipo con la hora mal debe poder jugar.
        using var certificate = request.CreateSelfSigned(
            new DateTimeOffset(2020, 1, 1, 0, 0, 0, TimeSpan.Zero),
            new DateTimeOffset(2049, 1, 1, 0, 0, 0, TimeSpan.Zero));
        return new(certificate.ExportCertificatePem(), key.ExportPkcs8PrivateKeyPem());
    }
}
