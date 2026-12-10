import Photos
import SwiftUI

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
    @State private var offset: CGSize = .zero
    @State private var inUscita = false
    @State private var mostraRiepilogo = false

    var body: some View {
        VStack(spacing: 0) {
            barra
            Group {
                if let asset = lib.coda.first {
                    SchedaView(asset: asset, offset: $offset, alFinire: { scorri($0) })
                        .id(asset.localIdentifier)
                        .padding(.horizontal, 16)
                } else {
                    Finito(mostraRiepilogo: $mostraRiepilogo)
                }
            }
            .frame(maxHeight: .infinity)
            comandi
        }
        .sheet(isPresented: $mostraRiepilogo) { RiepilogoView() }
    }

    private var barra: some View {
        HStack {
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
            }
            Spacer()
            Text("\(lib.coda.count) da guardare")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
            Button { mostraRiepilogo = true } label: {
                Label("\(lib.daEliminare.count)", systemImage: "trash")
                    .foregroundStyle(lib.daEliminare.isEmpty ? Color.gray : Color.red)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private var comandi: some View {
        HStack(spacing: 28) {
            bottone("xmark", .red, 64) { scorri(-1) }
            bottone("arrow.uturn.backward", .gray, 48) { lib.annulla() }
                .disabled(!lib.puoAnnullare)
            bottone("checkmark", .green, 64) { scorri(1) }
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

    /// -1 = elimina (sinistra), +1 = tieni (destra)
    private func scorri(_ direzione: CGFloat) {
        guard !inUscita, lib.coda.first != nil else { return }
        inUscita = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.easeIn(duration: 0.2)) {
            offset = CGSize(width: direzione * 600, height: offset.height)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            if direzione < 0 { lib.elimina() } else { lib.tieni() }
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { offset = .zero }
            inUscita = false
        }
    }
}

struct Finito: View {
    @EnvironmentObject var lib: Libreria
    @Binding var mostraRiepilogo: Bool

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
                    mostraRiepilogo = true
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
    let alFinire: (CGFloat) -> Void

    private var intensita: Double { min(1, abs(Double(offset.width)) / 120) }

    var body: some View {
        FotoView(asset: asset, fill: false, dimensione: CGSize(width: 1200, height: 1600))
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .overlay(
                RoundedRectangle(cornerRadius: 24)
                    .stroke(offset.width > 0 ? Color.green : Color.red, lineWidth: 5)
                    .opacity(intensita)
            )
            .overlay(alignment: .top) {
                HStack {
                    if offset.width > 20 { Etichetta(testo: "TIENI", colore: .green) }
                    Spacer()
                    if offset.width < -20 { Etichetta(testo: "ELIMINA", colore: .red) }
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
            .offset(x: offset.width, y: offset.height * 0.3)
            .rotationEffect(.degrees(Double(offset.width) / 25))
            .gesture(
                DragGesture()
                    .onChanged { offset = $0.translation }
                    .onEnded { valore in
                        if abs(valore.translation.width) > 110 {
                            alFinire(valore.translation.width < 0 ? -1 : 1)
                        } else {
                            withAnimation(.spring()) { offset = .zero }
                        }
                    }
            )
    }

    private var descrizione: String {
        var testo = asset.creationDate?.formatted(date: .abbreviated, time: .omitted) ?? "Senza data"
        if asset.mediaType == .video {
            testo += " · video \(Int(asset.duration)) s"
        } else if asset.mediaSubtypes.contains(.photoScreenshot) {
            testo += " · screenshot"
        }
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
    var dimensione = CGSize(width: 600, height: 800)
    @State private var immagine: UIImage?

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
            immagine = nil
            carica()
        }
    }

    private func carica() {
        let opzioni = PHImageRequestOptions()
        opzioni.deliveryMode = .opportunistic
        opzioni.resizeMode = .fast
        opzioni.isNetworkAccessAllowed = true     // foto su iCloud
        PHImageManager.default().requestImage(
            for: asset,
            targetSize: dimensione,
            contentMode: fill ? .aspectFill : .aspectFit,
            options: opzioni
        ) { img, _ in
            if let img {
                DispatchQueue.main.async { immagine = img }
            }
        }
    }
}

// MARK: - Riepilogo ed eliminazione

struct RiepilogoView: View {
    @EnvironmentObject var lib: Libreria
    @Environment(\.dismiss) private var dismiss
    private let colonne = [GridItem(.adaptive(minimum: 100), spacing: 6)]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if lib.daEliminare.isEmpty {
                    Spacer()
                    Text("Nessuna foto selezionata").foregroundStyle(.secondary)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: colonne, spacing: 6) {
                            ForEach(lib.daEliminare, id: \.localIdentifier) { asset in
                                Color.clear
                                    .aspectRatio(1, contentMode: .fit)
                                    .overlay {
                                        FotoView(asset: asset, fill: true,
                                                 dimensione: CGSize(width: 300, height: 300))
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .onTapGesture { lib.ripristina(asset) }
                            }
                        }
                        .padding(8)
                    }
                    Text("Tocca una foto per toglierla dalla lista. Le foto eliminate restano 30 giorni in «Eliminati di recente».")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                    Button {
                        lib.eliminaDefinitivamente { ok in
                            if ok { dismiss() }
                        }
                    } label: {
                        Text("Elimina \(lib.daEliminare.count) foto")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .controlSize(.large)
                    .padding(20)
                }
            }
            .navigationTitle("Da eliminare")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Chiudi") { dismiss() }
                }
            }
            .alert("Errore", isPresented: Binding(
                get: { lib.errore != nil },
                set: { if !$0 { lib.errore = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(lib.errore ?? "")
            }
        }
    }
}
