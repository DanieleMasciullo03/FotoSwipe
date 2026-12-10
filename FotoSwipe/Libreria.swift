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
    var id: String { rawValue }
}

/// Gestisce l'accesso alla libreria foto e lo stato delle scelte.
@MainActor
final class Libreria: ObservableObject {
    @Published var stato: PHAuthorizationStatus = .notDetermined
    @Published var coda: [PHAsset] = []            // ancora da guardare
    @Published var daEliminare: [PHAsset] = []     // scorse a sinistra
    @Published private(set) var storico: [(asset: PHAsset, eliminata: Bool)] = []
    @Published var errore: String?
    @Published var filtro: Filtro = .tutte { didSet { ricarica() } }
    @Published var ordine: Ordine = .recenti { didSet { ricarica() } }

    private var tenute: Set<String>
    private let chiaveTenute = "fotoTenute"

    init() {
        tenute = Set(UserDefaults.standard.stringArray(forKey: "fotoTenute") ?? [])
        stato = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if stato == .authorized || stato == .limited { ricarica() }
    }

    var puoAnnullare: Bool { !storico.isEmpty }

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
        coda = elenco
        storico = []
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
        daEliminare.append(asset)
        storico.append((asset, true))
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

    private func salvaTenute() {
        UserDefaults.standard.set(Array(tenute), forKey: chiaveTenute)
    }
}
