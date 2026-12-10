import Photos
import UIKit
import Vision

struct GruppoSimili: Identifiable {
    let id = UUID()
    let assets: [PHAsset]
    let migliore: Int          // indice della foto più nitida
}

struct RisultatoAnalisi: @unchecked Sendable {
    var stampa: VNFeaturePrintObservation?
    var nitidezza: Double
    static let vuoto = RisultatoAnalisi(stampa: nil, nitidezza: 0)
}

/// Analisi sul telefono con il framework Vision di Apple: nessuna foto lascia il dispositivo.
@MainActor
final class Analisi: ObservableObject {
    @Published var inCorso = false
    @Published var fatta = false
    @Published var progresso = 0.0
    @Published var totale = 0
    @Published var gruppi: [GruppoSimili] = []
    @Published var sfocate: [PHAsset] = []

    static let massimo = 4000       // foto analizzate al massimo
    static let soglia: Float = 0.30 // distanza sotto la quale due foto sono "simili"
    static let finestra = 6         // ogni foto è confrontata con le 6 precedenti
    static let quanteSfocate = 80

    private var attivita: Task<Void, Never>?
    private var nitidezze: [String: Double] = [:]

    /// Da eliminare di default: in ogni gruppo tutte tranne la più nitida.
    var suggerite: Set<String> {
        var s = Set<String>()
        for g in gruppi {
            for (i, a) in g.assets.enumerated() where i != g.migliore {
                s.insert(a.localIdentifier)
            }
        }
        return s
    }

    func avvia(_ origine: [PHAsset]) {
        guard !inCorso else { return }
        let foto = origine
            .filter { $0.mediaType == .image }
            .sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
        let selezione = Array(foto.suffix(Self.massimo))
        inCorso = true
        fatta = false
        progresso = 0
        totale = selezione.count
        gruppi = []
        sfocate = []
        nitidezze = [:]

        attivita = Task { [weak self] in
            var risultati = [RisultatoAnalisi](repeating: .vuoto, count: selezione.count)
            let blocco = 32
            var inizio = 0
            while inizio < selezione.count {
                if Task.isCancelled { break }
                let i0 = inizio
                let f0 = min(inizio + blocco, selezione.count)
                let parziale = await withTaskGroup(of: (Int, RisultatoAnalisi).self) { gruppo -> [RisultatoAnalisi] in
                    for k in i0..<f0 {
                        let asset = selezione[k]
                        gruppo.addTask(priority: .userInitiated) {
                            (k, Analisi.analizza(asset))
                        }
                    }
                    var out = [RisultatoAnalisi](repeating: .vuoto, count: f0 - i0)
                    for await (k, r) in gruppo { out[k - i0] = r }
                    return out
                }
                for (k, r) in parziale.enumerated() { risultati[i0 + k] = r }
                inizio = f0
                self?.progresso = Double(inizio) / Double(max(1, selezione.count))
            }
            guard let self = self else { return }
            if Task.isCancelled {
                self.inCorso = false
                return
            }
            self.concludi(selezione, risultati)
        }
    }

    func annulla() {
        attivita?.cancel()
        inCorso = false
    }

    /// Dopo che alcune foto sono state segnate: le toglie dai risultati.
    func rimuovi(_ ids: Set<String>) {
        sfocate.removeAll { ids.contains($0.localIdentifier) }
        gruppi = gruppi.compactMap { g in
            let resto = g.assets.filter { !ids.contains($0.localIdentifier) }
            guard resto.count >= 2 else { return nil }
            return GruppoSimili(assets: resto, migliore: indiceMigliore(resto))
        }
    }

    private func indiceMigliore(_ assets: [PHAsset]) -> Int {
        var migliore = 0
        var valore = -Double.infinity
        for (i, a) in assets.enumerated() {
            let v = nitidezze[a.localIdentifier] ?? 0
            if v > valore {
                valore = v
                migliore = i
            }
        }
        return migliore
    }

    private func concludi(_ foto: [PHAsset], _ risultati: [RisultatoAnalisi]) {
        let n = foto.count
        for i in 0..<n { nitidezze[foto[i].localIdentifier] = risultati[i].nitidezza }

        // Raggruppa le foto vicine che si assomigliano (union-find).
        var padre = Array(0..<n)
        func radice(_ x: Int) -> Int {
            var x = x
            while padre[x] != x {
                padre[x] = padre[padre[x]]
                x = padre[x]
            }
            return x
        }
        for i in 0..<n {
            guard let a = risultati[i].stampa else { continue }
            for j in max(0, i - Self.finestra)..<i {
                guard let b = risultati[j].stampa else { continue }
                var distanza: Float = 0
                if (try? a.computeDistance(&distanza, to: b)) != nil, distanza < Self.soglia {
                    padre[radice(i)] = radice(j)
                }
            }
        }
        var membri: [Int: [Int]] = [:]
        for i in 0..<n { membri[radice(i), default: []].append(i) }
        var trovati: [GruppoSimili] = []
        for (_, indici) in membri where indici.count >= 2 {
            let assets = indici.sorted().map { foto[$0] }
            trovati.append(GruppoSimili(assets: assets, migliore: indiceMigliore(assets)))
        }
        trovati.sort {
            ($0.assets.last?.creationDate ?? .distantPast) > ($1.assets.last?.creationDate ?? .distantPast)
        }
        gruppi = trovati

        // Le più sfocate (gli screenshot sono piatti per natura: si escludono).
        let candidate = (0..<n).filter {
            risultati[$0].stampa != nil && !foto[$0].mediaSubtypes.contains(.photoScreenshot)
        }
        sfocate = candidate
            .sorted { risultati[$0].nitidezza < risultati[$1].nitidezza }
            .prefix(Self.quanteSfocate)
            .map { foto[$0] }

        inCorso = false
        fatta = true
    }

    // MARK: - Calcolo su una singola foto (fuori dal thread principale)

    nonisolated static func analizza(_ asset: PHAsset) -> RisultatoAnalisi {
        let opzioni = PHImageRequestOptions()
        opzioni.isSynchronous = true
        opzioni.deliveryMode = .fastFormat
        opzioni.resizeMode = .fast
        opzioni.isNetworkAccessAllowed = false     // niente scaricamenti da iCloud
        var immagine: UIImage?
        PHImageManager.default().requestImage(
            for: asset,
            targetSize: CGSize(width: 256, height: 256),
            contentMode: .aspectFill,
            options: opzioni
        ) { img, _ in immagine = img }
        guard let cg = immagine?.cgImage else { return .vuoto }

        var stampa: VNFeaturePrintObservation?
        let richiesta = VNGenerateImageFeaturePrintRequest()
        richiesta.imageCropAndScaleOption = .scaleFill
        let gestore = VNImageRequestHandler(cgImage: cg, options: [:])
        if (try? gestore.perform([richiesta])) != nil {
            stampa = richiesta.results?.first as? VNFeaturePrintObservation
        }
        return RisultatoAnalisi(stampa: stampa, nitidezza: nitidezza(cg))
    }

    /// Varianza del laplaciano: più è alta, più la foto è nitida.
    nonisolated static func nitidezza(_ cg: CGImage) -> Double {
        let lato = 96
        var px = [UInt8](repeating: 0, count: lato * lato)
        let disegnato: Bool = px.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(
                data: buffer.baseAddress, width: lato, height: lato,
                bitsPerComponent: 8, bytesPerRow: lato,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: lato, height: lato))
            return true
        }
        guard disegnato else { return 0 }
        var somma = 0.0
        var somma2 = 0.0
        var n = 0.0
        for y in 1..<(lato - 1) {
            for x in 1..<(lato - 1) {
                let centro = Int(px[y * lato + x])
                let lap = 4 * centro
                    - Int(px[y * lato + x - 1]) - Int(px[y * lato + x + 1])
                    - Int(px[(y - 1) * lato + x]) - Int(px[(y + 1) * lato + x])
                let v = Double(lap)
                somma += v
                somma2 += v * v
                n += 1
            }
        }
        let media = somma / n
        return somma2 / n - media * media
    }
}
