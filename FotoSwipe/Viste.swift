import Photos
import SwiftUI

enum Azione { case elimina, tieni, eliminaSu }

enum Pannello: String, Identifiable {
    case riepilogo, analisi, griglia
    var id: String { rawValue }
}

// MARK: - Radice

struct RootView: View {
    @StateObject private var lib = Libreria()

    var body: some View {
        Group {
            switch lib.stato {
            case .authorized, .limited:
                SchermataPrincipale()
            case .notDetermined:
                Benvenuto()
            default:
                AccessoNegato()
            }
        }
        .environmentObject(lib)
        .background(Color.black.ignoresSafeArea())
    }
}

struct Benvenuto: View {
    @EnvironmentObject var lib: Libreria

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "photo.stack")
                .font(.system(size: 64))
                .foregroundStyle(.cyan)
            Text("FotoSwipe").font(.largeTitle.bold())
            Text("Scorri a sinistra per segnare una foto da eliminare, a destra per tenerla. Prima di cancellare qualsiasi cosa ti chiederò conferma.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Consenti l'accesso alle foto") { lib.chiediAccesso() }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
        }
        .padding(32)
    }
}

struct AccessoNegato: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill").font(.system(size: 48)).foregroundStyle(.secondary)
            Text("Serve l'accesso alle foto").font(.title2.bold())
            Text("Apri le Impostazioni e consenti l'accesso a tutte le foto per FotoSwipe.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Apri Impostazioni") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(32)
    }
}

// MARK: - Schermata principale

struct SchermataPrincipale: View {
    @EnvironmentObject var lib: Libreria
    @StateObject private var analisi = Analisi()
    @State private var offset: CGSize = .zero
    @State private var inUscita = false
    @State private var pannello: Pannello?

    var body: some View {
        VStack(spacing: 0) {
            barra
            ZStack {
                if let asset = lib.coda.first {
                    SchedaView(asset: asset, offset: $offset, alFinire: { scorri($0) })
                        .id(asset.localIdentifier)
                        .padding(.horizontal, 16)
                } else if lib.staCalcolando {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Calcolo le dimensioni…").foregroundStyle(.secondary)
                    }
                } else {
                    Finito(pannello: $pannello)
                }
            }
            .frame(maxHeight: .infinity)
            comandi
        }
        .sheet(item: $pannello) { p in
            switch p {
            case .riepilogo: RiepilogoView()
            case .analisi: AnalisiView(analisi: analisi)
            case .griglia: GrigliaView()
            }
        }
    }

    private var barra: some View {
        HStack(spacing: 16) {
            Menu {
                Picker("Mostra", selection: $lib.filtro) {
                    ForEach(Filtro.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker("Ordine", selection: $lib.ordine) {
                    ForEach(Ordine.allCases) { Text($0.rawValue).tag($0) }
                }
                Button("Rimetti in gioco le foto tenute") { lib.azzeraTenute() }
            } label: {
                Label(lib.filtro.rawValue, systemImage: "line.3.horizontal.decrease.circle")
                    .font(.subheadline)
            }
            Spacer()
            Text("\(lib.coda.count)")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button { pannello = .griglia } label: {
                Image(systemName: "square.grid.3x3")
            }
            Button { pannello = .analisi } label: {
                Image(systemName: "sparkles").foregroundStyle(.cyan)
            }
            Button { pannello = .riepilogo } label: {
                Label(etichettaCestino, systemImage: "trash")
                    .font(.subheadline)
                    .foregroundStyle(lib.daEliminare.isEmpty ? Color.gray : Color.red)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private var etichettaCestino: String {
        lib.daEliminare.isEmpty
            ? "0"
            : "\(lib.daEliminare.count) · \(Cache.testo(lib.liberabile))"
    }

    private var comandi: some View {
        HStack(spacing: 28) {
            bottone("xmark", .red, 64) { scorri(.elimina) }
            bottone("arrow.uturn.backward", .gray, 48) { lib.annulla() }
                .disabled(!lib.puoAnnullare)
            bottone("checkmark", .green, 64) { scorri(.tieni) }
        }
        .padding(.vertical, 16)
    }

    private func bottone(_ icona: String, _ colore: Color, _ lato: CGFloat,
                         azione: @escaping () -> Void) -> some View {
        Button(action: azione) {
            Image(systemName: icona)
                .font(.system(size: lato * 0.4, weight: .bold))
                .foregroundStyle(colore)
                .frame(width: lato, height: lato)
                .background(Circle().fill(colore.opacity(0.15)))
        }
    }

    private func scorri(_ azione: Azione) {
        guard !inUscita, lib.coda.first != nil else { return }
        inUscita = true
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let fuori: CGSize
        switch azione {
        case .elimina: fuori = CGSize(width: -600, height: offset.height)
        case .tieni: fuori = CGSize(width: 600, height: offset.height)
        case .eliminaSu: fuori = CGSize(width: offset.width, height: -1000)
        }
        withAnimation(.easeIn(duration: 0.15)) { offset = fuori }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            if azione == .tieni { lib.tieni() } else { lib.elimina() }
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { offset = .zero }
            inUscita = false
        }
    }
}

struct Finito: View {
    @EnvironmentObject var lib: Libreria
    @Binding var pannello: Pannello?

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 56))
                .foregroundStyle(.green)
            Text("Hai guardato tutto").font(.title2.bold())
            if lib.daEliminare.isEmpty {
                Text("Nessuna foto da eliminare.").foregroundStyle(.secondary)
            } else {
                Button("Rivedi le \(lib.daEliminare.count) foto da eliminare") {
                    pannello = .riepilogo
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
            }
        }
    }
}

// MARK: - Scheda con la foto

struct SchedaView: View {
    let asset: PHAsset
    @Binding var offset: CGSize
    let alFinire: (Azione) -> Void
    @State private var peso: Int64 = 0

    private var intensita: Double {
        let lato = abs(Double(offset.width)) / 120
        let su = Double(-offset.height) / 140
        return min(1, max(lato, su, 0))
    }

    private var coloreBordo: Color {
        if offset.width > 0 && abs(offset.width) > abs(offset.height) { return .green }
        return .red
    }

    var body: some View {
        FotoView(asset: asset, fill: false, dimensione: Cache.dimCard,
                 opzioni: Cache.opzioniCard)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .overlay(
                RoundedRectangle(cornerRadius: 24)
                    .stroke(coloreBordo, lineWidth: 5)
                    .opacity(intensita)
            )
            .overlay(alignment: .top) {
                HStack {
                    if offset.width > 20 { Etichetta(testo: "TIENI", colore: .green) }
                    Spacer()
                    if offset.width < -20 || offset.height < -40 {
                        Etichetta(testo: "ELIMINA", colore: .red)
                    }
                }
                .padding(20)
                .opacity(intensita)
            }
            .overlay(alignment: .bottomLeading) {
                Text(descrizione)
                    .font(.footnote.weight(.medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.55), in: Capsule())
                    .padding(14)
            }
            .offset(x: offset.width, y: offset.height)
            .rotationEffect(.degrees(Double(offset.width) / 25))
            .gesture(
                DragGesture()
                    .onChanged { offset = $0.translation }
                    .onEnded { valore in
                        let dx = valore.translation.width
                        let dy = valore.translation.height
                        if dy < -140 && abs(dx) < 100 {
                            alFinire(.eliminaSu)
                        } else if abs(dx) > 110 {
                            alFinire(dx < 0 ? .elimina : .tieni)
                        } else {
                            withAnimation(.spring(response: 0.25)) { offset = .zero }
                        }
                    }
            )
            .task { peso = Cache.peso(asset) }
    }

    private var descrizione: String {
        var testo = asset.creationDate?.formatted(date: .abbreviated, time: .omitted) ?? "Senza data"
        if asset.mediaType == .video {
            testo += " · video \(Int(asset.duration)) s"
        } else if asset.mediaSubtypes.contains(.photoScreenshot) {
            testo += " · screenshot"
        }
        if peso > 0 { testo += " · \(Cache.testo(peso))" }
        return testo
    }
}

struct Etichetta: View {
    let testo: String
    let colore: Color

    var body: some View {
        Text(testo)
            .font(.title2.weight(.heavy))
            .foregroundStyle(colore)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(colore, lineWidth: 3))
            .background(.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - Immagine caricata dalla libreria

struct FotoView: View {
    let asset: PHAsset
    var fill = false
    var dimensione = CGSize(width: 300, height: 300)
    var opzioni = Cache.opzioniMiniatura
    @State private var immagine: UIImage?

    init(asset: PHAsset, fill: Bool = false,
         dimensione: CGSize = CGSize(width: 300, height: 300),
         opzioni: PHImageRequestOptions = Cache.opzioniMiniatura) {
        self.asset = asset
        self.fill = fill
        self.dimensione = dimensione
        self.opzioni = opzioni
        // Se la foto è già stata preparata, compare subito, senza attesa.
        _immagine = State(initialValue: Cache.immagini.object(forKey: asset.localIdentifier as NSString))
    }

    var body: some View {
        ZStack {
            Color(white: 0.12)
            if let immagine {
                if fill {
                    Image(uiImage: immagine).resizable().scaledToFill()
                } else {
                    Image(uiImage: immagine).resizable().scaledToFit()
                }
            } else {
                ProgressView()
            }
            if asset.mediaType == .video {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .clipped()
        .task(id: asset.localIdentifier) {
            if immagine == nil { carica() }
        }
    }

    private func carica() {
        PHImageManager.default().requestImage(
            for: asset,
            targetSize: dimensione,
            contentMode: fill ? .aspectFill : .aspectFit,
            options: opzioni
        ) { img, _ in
            if let img = img {
                DispatchQueue.main.async { immagine = img }
            }
        }
    }
}
