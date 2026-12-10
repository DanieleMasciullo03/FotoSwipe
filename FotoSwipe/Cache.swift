import Photos
import UIKit

/// Strumenti condivisi: cache delle immagini, dimensioni dei file, testo.
enum Cache {
    static let immagini: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 12
        return c
    }()

    static let dimCard = CGSize(width: 1080, height: 1440)

    /// Per la foto in primo piano: un solo passaggio, qualità piena.
    static let opzioniPrecarica: PHImageRequestOptions = {
        let o = PHImageRequestOptions()
        o.deliveryMode = .highQualityFormat
        o.resizeMode = .fast
        o.isNetworkAccessAllowed = true       // foto su iCloud
        return o
    }()

    /// Mostra subito una versione sfocata, poi quella nitida.
    static let opzioniCard: PHImageRequestOptions = {
        let o = PHImageRequestOptions()
        o.deliveryMode = .opportunistic
        o.resizeMode = .fast
        o.isNetworkAccessAllowed = true
        return o
    }()

    static let opzioniMiniatura: PHImageRequestOptions = {
        let o = PHImageRequestOptions()
        o.deliveryMode = .opportunistic
        o.resizeMode = .fast
        o.isNetworkAccessAllowed = true
        return o
    }()

    /// Spazio occupato dalla foto (originale + eventuali modifiche), in byte.
    static func peso(_ asset: PHAsset) -> Int64 {
        var totale: Int64 = 0
        for risorsa in PHAssetResource.assetResources(for: asset) {
            if let n = risorsa.value(forKey: "fileSize") as? NSNumber {
                totale += n.int64Value
            }
        }
        return totale
    }

    static func testo(_ byte: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: byte, countStyle: .file)
    }
}
