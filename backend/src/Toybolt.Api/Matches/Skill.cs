namespace Toybolt.Api.Matches;

public sealed record Skill(double Mu, double Sigma);

/// <summary>Plackett-Luce de Weng-Lin, con cada jugador como un equipo de uno.</summary>
public static class PlackettLuce
{
    private const double Beta = 25.0 / 6;
    private const double Kappa = 0.0001;

    /// <summary>`ranks`: menor es mejor; los iguales empatan.</summary>
    public static IReadOnlyList<Skill> Update(IReadOnlyList<Skill> skills, IReadOnlyList<int> ranks)
    {
        var count = skills.Count;
        var c = Math.Sqrt(skills.Sum(s => s.Sigma * s.Sigma + Beta * Beta));
        var weights = skills.Select(s => Math.Exp(s.Mu / c)).ToArray();
        var sums = new double[count];
        var ties = new int[count];
        for (var q = 0; q < count; q++)
        {
            for (var i = 0; i < count; i++)
            {
                if (ranks[i] >= ranks[q])
                    sums[q] += weights[i];
                if (ranks[i] == ranks[q])
                    ties[q]++;
            }
        }

        var result = new Skill[count];
        for (var i = 0; i < count; i++)
        {
            double omega = 0, delta = 0;
            for (var q = 0; q < count; q++)
            {
                if (ranks[q] > ranks[i])
                    continue;
                var p = weights[i] / sums[q];
                omega += ((q == i ? 1 : 0) - p) / ties[q];
                delta += p * (1 - p) / ties[q];
            }

            var (mu, sigma) = skills[i];
            var variance = sigma * sigma;
            omega *= variance / c;
            delta *= variance / (c * c) * (sigma / c);
            result[i] = new(mu + omega, sigma * Math.Sqrt(Math.Max(1 - delta, Kappa)));
        }

        return result;
    }
}

public sealed record QueueEntry(Guid PartyId, int Protocol, string Category, int Size, double Skill, DateTime Since);

/// <summary>Arma carreras a partir de las colas por protocolo y categoría. Nunca separa un grupo.</summary>
public static class Matchmaking
{
    private const double Margin = 4;
    private const double MarginStepSeconds = 10;

    public static IReadOnlyList<IReadOnlyList<QueueEntry>> Form(
        IEnumerable<QueueEntry> entries, DateTime now, TimeSpan botFill, int seats)
    {
        var races = new List<IReadOnlyList<QueueEntry>>();
        foreach (var queue in entries.GroupBy(e => (e.Protocol, e.Category)))
        {
            var waiting = queue.OrderBy(e => e.Since).ThenBy(e => e.PartyId).ToList();
            for (var first = 0; first < waiting.Count;)
            {
                var anchor = waiting[first];
                var wait = now - anchor.Since;
                var margin = Margin + Margin * Math.Floor(Math.Max(0, wait.TotalSeconds) / MarginStepSeconds);
                var chosen = new List<QueueEntry> { anchor };
                var players = anchor.Size;
                var total = anchor.Skill * anchor.Size;
                foreach (var other in waiting.Skip(first + 1))
                {
                    if (players + other.Size > seats || Math.Abs(other.Skill - total / players) > margin)
                        continue;
                    chosen.Add(other);
                    players += other.Size;
                    total += other.Skill * other.Size;
                }

                if (players >= seats || wait >= botFill)
                {
                    races.Add(chosen);
                    waiting.RemoveAll(chosen.Contains);
                }
                else
                {
                    first++;
                }
            }
        }

        return races;
    }
}
