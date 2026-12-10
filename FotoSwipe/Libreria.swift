import Photos
import UIKit

enum Filtro: String, CaseIterable, Identifiable {
    case tutte = "Tutte"
    case screenshot = "Screenshot"
    case video = "Video"
    var id: String { rawValue }
}

enum Ordine: String, CaseIterable, Identifiable {
    case recenti = "Più recenti"
    case vecchie = "Più vecchie"
    case pesanti = "Più pesanti"
    var id: String { rawValue }
}

/// Gestisce l'accesso alla libreria foto e lo stato delle scelte.
@MainActor
final class Libreria: ObservableObject {
    @Published var stato: PHAuthorizationStatus = .notDetermined
    @Published var coda: [PHAsset] = [] { didSet { precarica() } }   // ancora da guardare
    @Published var daEliminare: [PHAsset] = []                      // da eliminare
    @Published private(set) var storico: [(asset: PHAsset, eliminata: Bool)] = []
    @Published var staCalcolando = false
    @Published var errore: String?
    @Published var filtro: Filtro = .tutte { didSet { ricarica() } }
    @Published var ordine: Ordine = .recenti { didSet { ricarica() } }

    private var tenute: Set<String>
    private var pesi: [String: Int64] = [:]
    private var inRichiesta: Set<String> = []
    private var caricamento: Task<Void, Never>?
    private let chiaveTenute = "fotoTenute"

    init() {
        tenute = Set(UserDefaults.standard.stringArray(forKey: "fotoTenute") ?? [])
        stato = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if stato == .authorized || stato == .limited { ricarica() }
    }

    var puoAnnullare: Bool { !storico.isEmpty }

    /// Spazio che si libererebbe eliminando le foto scelte.
    var liberabile: Int64 {
        daEliminare.reduce(0) { $0 + (pesi[$1.localIdentifier] ?? 0) }
    }

    func chiediAccesso() {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { nuovo in
            Task { @MainActor in
                self.stato = nuovo
                if nuovo == .authorized || nuovo == .limited { self.ricarica() }
            }
        }
    }

    func ricarica() {
        guard stato == .authorized || stato == .limited else { return }
        caricamento?.cancel()
        let opzioni = PHFetchOptions()
        opzioni.sortDescriptors = [
            NSSortDescriptor(key: "creationDate", ascending: ordine == .vecchie)
        ]
        switch filtro {
        case .tutte:
            break
        case .screenshot:
            opzioni.predicate = NSPredicate(
                format: "(mediaSubtypes & %d) != 0",
                PHAssetMediaSubtype.photoScreenshot.rawValue)
        case .video:
            opzioni.predicate = NSPredicate(
                format: "mediaType == %d", PHAssetMediaType.video.rawValue)
        }
        let marcate = Set(daEliminare.map { $0.localIdentifier })
        let risultato = PHAsset.fetchAssets(with: opzioni)
        var elenco: [PHAsset] = []
        elenco.reserveCapacity(risultato.count)
        risultato.enumerateObjects { asset, _, _ in
            if !self.tenute.contains(asset.localIdentifier)
                && !marcate.contains(asset.localIdentifier) {
                elenco.append(asset)
            }
        }
        storico = []
        if ordine == .pesanti {
            coda = []
            staCalcolando = true
            let assets = elenco
            let noti = pesi
            caricamento = Task { [weak self] in
                let nuovi = await Task.detached(priority: .userInitiated) { () -> [String: Int64] in
                    var d: [String: Int64] = [:]
                    for a in assets where noti[a.localIdentifier] == nil {
                        d[a.localIdentifier] = Cache.peso(a)
                    }
                    return d
                }.value
                guard let self = self, !Task.isCancelled else { return }
                self.pesi.merge(nuovi) { _, nuovo in nuovo }
                self.coda = assets.sorted {
                    (self.pesi[$0.localIdentifier] ?? 0) > (self.pesi[$1.localIdentifier] ?? 0)
                }
                self.staCalcolando = false
            }
        } else {
            staCalcolando = false
            coda = elenco
        }
    }

    func tieni() {
        guard let asset = coda.first else { return }
        coda.removeFirst()
        tenute.insert(asset.localIdentifier)
        salvaTenute()
        storico.append((asset, false))
    }

    func elimina() {
        guard let asset = coda.first else { return }
        coda.removeFirst()
        if pesi[asset.localIdentifier] == nil { pesi[asset.localIdentifier] = Cache.peso(asset) }
        daEliminare.append(asset)
        storico.append((asset, true))
    }

    /// Segna in blocco più foto (griglia, analisi intelligente).
    func marca(_ assets: [PHAsset]) {
        let ids = Set(assets.map { $0.localIdentifier })
        var gia = Set(daEliminare.map { $0.localIdentifier })
        for a in assets where !gia.contains(a.localIdentifier) {
            gia.insert(a.localIdentifier)
            if pesi[a.localIdentifier] == nil { pesi[a.localIdentifier] = Cache.peso(a) }
            daEliminare.append(a)
        }
        coda.removeAll { ids.contains($0.localIdentifier) }
        storico = []
    }

    func annulla() {
        guard let ultimo = storico.popLast() else { return }
        if ultimo.eliminata {
            daEliminare.removeAll { $0.localIdentifier == ultimo.asset.localIdentifier }
        } else {
            tenute.remove(ultimo.asset.localIdentifier)
            salvaTenute()
        }
        coda.insert(ultimo.asset, at: 0)
    }

    /// Dal riepilogo: toglie una foto dalla lista e la rimette in coda.
    func ripristina(_ asset: PHAsset) {
        daEliminare.removeAll { $0.localIdentifier == asset.localIdentifier }
        coda.insert(asset, at: 0)
    }

    func azzeraTenute() {
        tenute = []
        salvaTenute()
        ricarica()
    }

    /// iOS mostra comunque la propria conferma. Le foto vanno in "Eliminati di recente".
    func eliminaDefinitivamente(completamento: @escaping (Bool) -> Void) {
        let da = daEliminare
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.deleteAssets(da as NSArray)
        }) { ok, errore in
            Task { @MainActor in
                if ok {
                    self.daEliminare = []
                    self.storico = []
                } else if let e = errore as NSError?, e.code != 3072 {   // 3072 = annullato
                    self.errore = e.localizedDescription
                }
                completamento(ok)
            }
        }
    }

    /// Prepara in anticipo le prossime foto, così lo scorrimento è immediato.
    private func precarica() {
        for asset in coda.prefix(5) {
            let id = asset.localIdentifier
            if Cache.immagini.object(forKey: id as NSString) != nil || inRichiesta.contains(id) {
                continue
            }
            inRichiesta.insert(id)
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: Cache.dimCard,
                contentMode: .aspectFit,
                options: Cache.opzioniPrecarica
            ) { img, info in
                let degradata = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                if let img = img, !degradata {
                    Cache.immagini.setObject(img, forKey: id as NSString)
                }
                Task { @MainActor in self.inRichiesta.remove(id) }
            }
        }
    }

    private func salvaTenute() {
        UserDefaults.standard.set(Array(tenute), forKey: chiaveTenute)
    }
}
