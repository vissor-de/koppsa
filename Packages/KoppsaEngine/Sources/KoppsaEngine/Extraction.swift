import Foundation
import KoppsaColor

/// One colour region found in an image (doc 02, 4.2 to 4.5).
public struct Cluster: Sendable, Hashable, Codable {
    /// Stable index after merging, in order of descending pixel count.
    public let index: Int
    public let centroid: OKLab
    public let pixelCount: Int
    public let coverage: Double
    public let compactness: Double
    public let salience: Double
    /// One entry per pixel, row-major, same size as the image.
    public let mask: [Bool]
}

/// The cached result of clustering one image. Changing the tone count reruns only `Extraction.select`.
public struct ClusterSet: Sendable, Hashable, Codable {
    public let width: Int
    public let height: Int
    public let seed: UInt64
    public let clusters: [Cluster]
    /// Pixel-weighted over the whole image.
    public let meanL: Double
    public let meanC: Double
}

/// KoppsaColor's distances, named so `Extraction.Threshold` can repeat them.
private typealias ColourThreshold = Threshold

/// The Image door's two extraction options (screen 09). Changing one reruns only the selection.
public struct ExtractionOptions: Sendable, Hashable, Codable {
    /// Always keep the most salient small vivid cluster (doc 02, 4.6). Off: accents compete on the score.
    public var includeSmallAccents: Bool
    /// Leave near-white clusters (L >= 0.90) out of the palette and its weights.
    public var ignoreNearWhite: Bool

    public init(includeSmallAccents: Bool = true, ignoreNearWhite: Bool = false) {
        self.includeSmallAccents = includeSmallAccents
        self.ignoreNearWhite = ignoreNearWhite
    }
}

/// Palette extraction from pixels (doc 02, 4).
public enum Extraction: Sendable, Hashable {
    /// Distances and limits of clustering and selection (doc 02, 4.2 and 4.6).
    public enum Threshold {
        /// Clusters closer than this merge (4.2).
        public static let duplicate = ColourThreshold.duplicate
        public static let distinct = ColourThreshold.distinct
        /// Two selected tones are never closer than this (C2d).
        public static let nearDuplicate = 0.10
        /// Extremes: near white at or above, near black at or below this L, kept from 1% coverage.
        public static let nearWhite = 0.90
        public static let nearBlack = 0.20
        public static let extremeCoverage = 0.01
        /// Small accents: chroma and coverage at least this.
        public static let accentChroma = 0.10
        public static let accentCoverage = 0.005
        /// The older salience accent (4.6 step 3).
        public static let accentSalience = 0.6
        public static let salientCoverage = 0.003
    }

    /// Weights of the salience terms (doc 02, 4.5, v2).
    public struct SalienceWeights: Sendable, Hashable, Codable {
        public var chroma: Double
        public var light: Double
        public var compact: Double
        public var hue: Double

        public static let current = SalienceWeights(chroma: 0.40, light: 0.20, compact: 0.15, hue: 0.25)
    }

    static let k = 16
    static let maxIterations = 30
    static let convergence = 0.001

    // MARK: - Clustering (4.2 to 4.5)

    public static func clusters(_ image: LabImage, seed: UInt64) -> ClusterSet {
        // Opaque pixels, flattened.
        var positions = [Int]()
        var points = [Double]()
        positions.reserveCapacity(image.pixels.count)
        points.reserveCapacity(image.pixels.count * 3)
        var sumL = 0.0, sumC = 0.0
        var hueX = 0.0, hueY = 0.0  // chroma-weighted hue vector: C · (cos h, sin h) = (a, b)
        for (i, p) in image.pixels.enumerated() {
            guard let p else { continue }
            positions.append(i)
            points.append(p.L); points.append(p.a); points.append(p.b)
            sumL += p.L
            let c = (p.a * p.a + p.b * p.b).squareRoot()
            sumC += c
            if c >= OKLCH.achromaticThreshold { hueX += p.a; hueY += p.b }
        }
        let n = positions.count
        guard n > 0 else {
            return ClusterSet(width: image.width, height: image.height, seed: seed, clusters: [], meanL: 0, meanC: 0)
        }
        let meanL = sumL / Double(n), meanC = sumC / Double(n)
        // Image hue centre: circular mean of pixel hues weighted by chroma; nil when the image has no hue.
        let hueLength = (hueX * hueX + hueY * hueY).squareRoot()
        let imageHueCentre: Double? = hueLength >= 1e-9 ? Hue.normalised(atan2(hueY, hueX) * 180 / .pi) : nil

        // 1. Over-segment with k-means.
        var rng = SplitMix64(seed: seed)
        var centroids = kMeansPlusPlus(points, count: n, rng: &rng)
        var labels = [Int](repeating: 0, count: n)
        kMeans(points, count: n, centroids: &centroids, labels: &labels)

        // Accumulate per-centroid sums; drop empty clusters.
        let k = centroids.count / 3
        var groups = [(sum: (Double, Double, Double), count: Int, members: [Int])](
            repeating: ((0, 0, 0), 0, []), count: k)
        for i in 0..<n {
            let c = labels[i]
            groups[c].sum.0 += points[3 * i]
            groups[c].sum.1 += points[3 * i + 1]
            groups[c].sum.2 += points[3 * i + 2]
            groups[c].count += 1
            groups[c].members.append(i)
        }
        var merged: [(centroid: OKLab, count: Int, members: [Int])] = groups.compactMap { g in
            guard g.count > 0 else { return nil }
            let c = Double(g.count)
            return (OKLab(L: g.sum.0 / c, a: g.sum.1 / c, b: g.sum.2 / c), g.count, g.members)
        }

        // 2. Merge the two closest clusters while closer than `duplicate`.
        while merged.count > 1 {
            var best: (i: Int, j: Int, d: Double)?
            for i in 0..<merged.count {
                for j in (i + 1)..<merged.count {
                    let d = merged[i].centroid.distance(to: merged[j].centroid)
                    if d < Threshold.duplicate, d < (best?.d ?? .infinity) { best = (i, j, d) }
                }
            }
            guard let (i, j, _) = best else { break }
            let a = merged[i], b = merged[j]
            let wa = Double(a.count), wb = Double(b.count), w = wa + wb
            let centroid = OKLab(
                L: (a.centroid.L * wa + b.centroid.L * wb) / w,
                a: (a.centroid.a * wa + b.centroid.a * wb) / w,
                b: (a.centroid.b * wa + b.centroid.b * wb) / w
            )
            merged[i] = (centroid, a.count + b.count, a.members + b.members)
            merged.remove(at: j)
        }

        // Stable order: descending pixel count, then centroid L, a, b.
        merged.sort { x, y in
            if x.count != y.count { return x.count > y.count }
            if x.centroid.L != y.centroid.L { return x.centroid.L < y.centroid.L }
            if x.centroid.a != y.centroid.a { return x.centroid.a < y.centroid.a }
            return x.centroid.b < y.centroid.b
        }

        // Label image (-1 = transparent) for masks and connectivity.
        var labelImage = [Int](repeating: -1, count: image.pixels.count)
        for (index, cluster) in merged.enumerated() {
            for member in cluster.members { labelImage[positions[member]] = index }
        }
        let largest = largestComponents(labelImage, width: image.width, height: image.height, clusterCount: merged.count)

        let clusters = merged.enumerated().map { index, c -> Cluster in
            let coverage = Double(c.count) / Double(n)  // 4.3
            let compactness = Double(largest[index]) / Double(c.count)  // 4.4
            let lch = OKLCH(c.centroid)
            let chromaPop = clamp01((lch.C - meanC) / 0.15)  // 4.5 (v2)
            let lightPop = clamp01(abs(lch.L - meanL) / 0.5)
            var huePop = 0.0
            if let centre = imageHueCentre, lch.hasHue {
                huePop = clamp01(abs(Hue.difference(from: centre, to: lch.h)) / 90) * clamp01(lch.C / 0.08)
            }
            let w = SalienceWeights.current
            let salience = w.chroma * chromaPop + w.light * lightPop + w.compact * compactness + w.hue * huePop
            return Cluster(
                index: index,
                centroid: c.centroid,
                pixelCount: c.count,
                coverage: coverage,
                compactness: compactness,
                salience: salience,
                mask: labelImage.map { $0 == index }
            )
        }
        return ClusterSet(width: image.width, height: image.height, seed: seed, clusters: clusters, meanL: meanL, meanC: meanC)
    }

    /// k-means++ seeding. Stops early when every remaining point coincides with a centre.
    static func kMeansPlusPlus(_ points: [Double], count n: Int, rng: inout SplitMix64) -> [Double] {
        var centroids = [Double]()
        centroids.reserveCapacity(k * 3)
        let first = Int(rng.next() % UInt64(n))
        centroids += [points[3 * first], points[3 * first + 1], points[3 * first + 2]]

        var nearest = [Double](repeating: 0, count: n)
        points.withUnsafeBufferPointer { p in
            for i in 0..<n {
                let dL = p[3 * i] - centroids[0], da = p[3 * i + 1] - centroids[1], db = p[3 * i + 2] - centroids[2]
                nearest[i] = dL * dL + da * da + db * db
            }
        }
        while centroids.count < k * 3 {
            let total = nearest.reduce(0, +)
            guard total > 0 else { break }
            let target = rng.nextUnit() * total
            var running = 0.0, chosen = n - 1
            for i in 0..<n {
                running += nearest[i]
                if running > target { chosen = i; break }
            }
            let c = (points[3 * chosen], points[3 * chosen + 1], points[3 * chosen + 2])
            centroids += [c.0, c.1, c.2]
            points.withUnsafeBufferPointer { p in
                nearest.withUnsafeMutableBufferPointer { d in
                    for i in 0..<n {
                        let dL = p[3 * i] - c.0, da = p[3 * i + 1] - c.1, db = p[3 * i + 2] - c.2
                        let dist = dL * dL + da * da + db * db
                        if dist < d[i] { d[i] = dist }
                    }
                }
            }
        }
        return centroids
    }

    /// Lloyd iterations: at most 30, stopping when no centroid moves more than 0.001.
    static func kMeans(_ points: [Double], count n: Int, centroids: inout [Double], labels: inout [Int]) {
        let k = centroids.count / 3
        var sums = [Double](repeating: 0, count: k * 3)
        var counts = [Int](repeating: 0, count: k)
        for _ in 0..<maxIterations {
            // Assign each point to its nearest centroid (lowest index wins a tie).
            points.withUnsafeBufferPointer { p in
                centroids.withUnsafeBufferPointer { c in
                    labels.withUnsafeMutableBufferPointer { l in
                        for i in 0..<n {
                            let x = p[3 * i], y = p[3 * i + 1], z = p[3 * i + 2]
                            var best = 0, bestD = Double.infinity
                            for j in 0..<k {
                                let dL = x - c[3 * j], da = y - c[3 * j + 1], db = z - c[3 * j + 2]
                                let d = dL * dL + da * da + db * db
                                if d < bestD { bestD = d; best = j }
                            }
                            l[i] = best
                        }
                    }
                }
            }
            // Recompute centroids; an empty cluster keeps its centroid.
            for j in 0..<(k * 3) { sums[j] = 0 }
            for j in 0..<k { counts[j] = 0 }
            for i in 0..<n {
                let j = labels[i]
                sums[3 * j] += points[3 * i]
                sums[3 * j + 1] += points[3 * i + 1]
                sums[3 * j + 2] += points[3 * i + 2]
                counts[j] += 1
            }
            var maxMove = 0.0
            for j in 0..<k where counts[j] > 0 {
                let c = Double(counts[j])
                let L = sums[3 * j] / c, a = sums[3 * j + 1] / c, b = sums[3 * j + 2] / c
                let dL = L - centroids[3 * j], da = a - centroids[3 * j + 1], db = b - centroids[3 * j + 2]
                maxMove = max(maxMove, (dL * dL + da * da + db * db).squareRoot())
                centroids[3 * j] = L; centroids[3 * j + 1] = a; centroids[3 * j + 2] = b
            }
            if maxMove <= convergence { break }
        }
    }

    /// Size of the largest 8-connected component of each cluster.
    static func largestComponents(_ labels: [Int], width: Int, height: Int, clusterCount: Int) -> [Int] {
        var largest = [Int](repeating: 0, count: clusterCount)
        var visited = [Bool](repeating: false, count: labels.count)
        var stack = [Int]()
        for start in 0..<labels.count {
            let label = labels[start]
            guard label >= 0, !visited[start] else { continue }
            visited[start] = true
            stack.append(start)
            var size = 0
            while let p = stack.popLast() {
                size += 1
                let x = p % width, y = p / width
                for dy in -1...1 {
                    let ny = y + dy
                    guard ny >= 0, ny < height else { continue }
                    for dx in -1...1 where dx != 0 || dy != 0 {
                        let nx = x + dx
                        guard nx >= 0, nx < width else { continue }
                        let q = ny * width + nx
                        if !visited[q], labels[q] == label {
                            visited[q] = true
                            stack.append(q)
                        }
                    }
                }
            }
            largest[label] = max(largest[label], size)
        }
        return largest
    }

    // MARK: - Selection (4.6, 4.7)

    /// Picks up to `n` tones (doc 02, 4.6). Locked clusters (by index) are always picked, and `n` never goes below
    /// their count. Then, while there is room: the base (largest cluster), the extremes, the small accent, then the
    /// best score among clusters at least `nearDuplicate` from every pick. Returns fewer tones when fewer qualify;
    /// never invents tones. Tones come in descending weight order.
    public static func select(_ set: ClusterSet, count n: Int, locked: Set<Int> = [],
                              options: ExtractionOptions = .init(), imageID: UUID) -> [Tone] {
        let clusters = set.clusters
        guard !clusters.isEmpty else { return [] }
        let lockedIndices = locked.filter { $0 >= 0 && $0 < clusters.count }.sorted()
        let target = max(n, lockedIndices.count)
        guard target > 0 else { return [] }

        func isNearWhite(_ i: Int) -> Bool { clusters[i].centroid.L >= Threshold.nearWhite }
        // Ignored near-white clusters take no part, not even in the weights. Locked ones stay.
        let usable = clusters.indices.filter { !(options.ignoreNearWhite && isNearWhite($0) && !locked.contains($0)) }
        guard !usable.isEmpty else { return [] }
        // Safe: usable is checked not empty above.
        let maxCoverage = usable.map { clusters[$0].coverage }.max()!

        func gap(_ i: Int, _ picked: [Int]) -> Double {
            picked.map { clusters[i].centroid.distance(to: clusters[$0].centroid) }.min() ?? .infinity
        }
        func isFree(_ i: Int, from picked: [Int]) -> Bool { gap(i, picked) >= Threshold.nearDuplicate }
        // Score v2, recomputed against the current picks:
        // novelty = clamp(min distance to any picked cluster / 0.25, 0, 1)
        // score = 0.45 · normalisedCoverage + 0.35 · salience + 0.20 · novelty
        func score(_ i: Int, against picked: [Int]) -> Double {
            let nearest = picked.isEmpty ? 0.25 : gap(i, picked)
            let novelty = clamp01(nearest / 0.25)
            return 0.45 * (clusters[i].coverage / maxCoverage) + 0.35 * clusters[i].salience + 0.20 * novelty
        }

        var picked = lockedIndices
        func keep(_ i: Int?) {
            guard let i, picked.count < target, !picked.contains(i), isFree(i, from: picked) else { return }
            picked.append(i)
        }
        func best(_ candidates: [Int], by key: (Int) -> Double) -> Int? {
            candidates.max { a, b in key(a) != key(b) ? key(a) < key(b) : a > b }
        }

        // 1. The base: the largest usable cluster.
        if picked.count < target, let base = usable.first, !picked.contains(base) { picked.append(base) }
        // 2. Extremes: the largest near black, and the largest near white (unless ignored), from 1% coverage.
        let extremes = usable.filter { clusters[$0].coverage >= Threshold.extremeCoverage }
        keep(best(extremes.filter { clusters[$0].centroid.L <= Threshold.nearBlack }) { clusters[$0].coverage })
        keep(best(extremes.filter(isNearWhite)) { clusters[$0].coverage })
        // 3. The small accent: the most salient cluster with C >= 0.10 and coverage >= 0.5%; then the salience
        //    accent (salience >= 0.6, coverage >= 0.3%) when none was picked yet.
        if options.includeSmallAccents {
            let vivid = usable.filter {
                OKLCH(clusters[$0].centroid).C >= Threshold.accentChroma && clusters[$0].coverage >= Threshold.accentCoverage
            }
            keep(best(vivid) { clusters[$0].salience })
            if !picked.contains(where: { clusters[$0].salience >= Threshold.accentSalience }) {
                let salient = usable.filter {
                    clusters[$0].salience >= Threshold.accentSalience && clusters[$0].coverage >= Threshold.salientCoverage
                }
                keep(best(salient.filter { isFree($0, from: picked) }) { score($0, against: picked) })
            }
        }
        // 4. Greedy by score, every pick at least `nearDuplicate` from the others.
        while picked.count < target {
            let candidates = usable.filter { !picked.contains($0) && isFree($0, from: picked) }
            guard let next = best(candidates, by: { score($0, against: picked) }) else { break }
            picked.append(next)
        }

        // Weights: own pixels plus those of every unpicked usable cluster closest to it.
        // Safe: every pick is checked against picked before it is added, so the indices are distinct.
        var pixels = Dictionary(uniqueKeysWithValues: picked.map { ($0, clusters[$0].pixelCount) })
        for i in usable where !picked.contains(i) {
            var nearest = picked[0], nearestD = Double.infinity
            for p in picked {
                let d = clusters[i].centroid.distance(to: clusters[p].centroid)
                if d < nearestD { nearestD = d; nearest = p }
            }
            pixels[nearest, default: 0] += clusters[i].pixelCount
        }
        let total = Double(pixels.values.reduce(0, +))

        let tones = picked.map { i in
            Tone(
                id: toneID(seed: set.seed, clusterIndex: i),
                color: OKLCH(clusters[i].centroid),
                // Safe: every picked cluster gets its own pixels first.
                weight: Double(pixels[i]!) / total,
                salience: clusters[i].salience,
                role: nil,
                locked: locked.contains(i),
                origin: .image(imageID: imageID, position: position(of: clusters[i], width: set.width, height: set.height))
            )
        }
        let order = zip(picked, tones).sorted { x, y in
            x.1.weight != y.1.weight ? x.1.weight > y.1.weight : x.0 < y.0
        }
        return order.map(\.1)
    }

    /// The cluster's representative pixel (build step H9b): the centre of its pixels, or the nearest of its own
    /// pixels when the centre is not one, given at the pixel's middle in 0...1 of the image. Nil for an empty mask.
    public static func position(of cluster: Cluster, width w: Int, height h: Int) -> ImagePosition? {
        guard w > 0, h > 0, cluster.mask.count == w * h else { return nil }
        var sx = 0.0, sy = 0.0, n = 0.0
        for (p, on) in cluster.mask.enumerated() where on {
            sx += Double(p % w); sy += Double(p / w); n += 1
        }
        guard n > 0 else { return nil }
        var x = sx / n, y = sy / n
        let centre = Int(y.rounded()) * w + Int(x.rounded())
        if !(cluster.mask.indices.contains(centre) && cluster.mask[centre]) {
            var best = Double.infinity
            var bx = x, by = y
            for (p, on) in cluster.mask.enumerated() where on {
                let dx = Double(p % w) - x, dy = Double(p / w) - y
                let d = dx * dx + dy * dy
                if d < best { best = d; bx = Double(p % w); by = Double(p / w) }
            }
            x = bx; y = by
        } else {
            x = x.rounded(); y = y.rounded()
        }
        return ImagePosition(x: (x + 0.5) / Double(w), y: (y + 0.5) / Double(h))
    }

    /// Deterministic tone ID from the seed and the cluster index, so a cluster keeps its ID when `n` changes.
    public static func toneID(seed: UInt64, clusterIndex: Int) -> UUID {
        var rng = SplitMix64(seed: seed ^ UInt64(truncatingIfNeeded: clusterIndex))
        let a = rng.next(), b = rng.next()
        func byte(_ v: UInt64, _ i: Int) -> UInt8 { UInt8(truncatingIfNeeded: v >> (8 * UInt64(i))) }
        return UUID(uuid: (
            byte(a, 0), byte(a, 1), byte(a, 2), byte(a, 3), byte(a, 4), byte(a, 5), byte(a, 6), byte(a, 7),
            byte(b, 0), byte(b, 1), byte(b, 2), byte(b, 3), byte(b, 4), byte(b, 5), byte(b, 6), byte(b, 7)
        ))
    }

    private static func clamp01(_ x: Double) -> Double { min(max(x, 0), 1) }
}
