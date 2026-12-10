import Photos
import SwiftUI

private let colonneGriglia = [GridItem(.adaptive(minimum: 100), spacing: 6)]

// MARK: - Miniatura selezionabile

struct Miniatura: View {
    let asset: PHAsset
    let selezionata: Bool
    var migliore = false

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                FotoView(asset: asset, fill: true, dimensione: CGSize(width: 300, height: 300))
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(selezionata ? Color.red : (migliore ? Color.green : Color.clear),
                            lineWidth: 3)
            )
            .overlay(alignment: .topTrailing) {
                if selezionata {
                    Image(systemName: "trash.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.white, .red)
                        .padding(4)
                } else if migliore {
                    Image(systemName: "star.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.white, .green)
                        .padding(4)
                }
            }
    }
}

// MARK: - Analisi intelligente

struct AnalisiView: View {
    @EnvironmentObject var lib: Libreria
    @ObservedObject var analisi: Analisi
    @Environment(\.dismiss) private var dismiss
    @State private var scheda = 0
    @State private var scelte: Set<String> = []

    var body: some View {
        NavigationStack {
            Group {
                if analisi.inCorso {
                    avanzamento
                } else if analisi.fatta {
                    risultati
                } else {
                    introduzione
                }
            }
            .navigationTitle("Analisi intelligente")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Chiudi") { dismiss() }
                }
            }
        }
        .onAppear { if scelte.isEmpty { scelte = analisi.suggerite } }
        .onChange(of: analisi.fatta) { _ in scelte = analisi.suggerite }
    }

    private var introduzione: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "sparkles").font(.system(size: 52)).foregroundStyle(.cyan)
            Text("Trova foto simili e sfocate").font(.title3.bold())
            Text("L'analisi avviene sul tuo iPhone: nessuna foto viene inviata a nessuno. Raggruppa gli scatti quasi identici e propone di tenere il più nitido, poi elenca le foto più sfocate. Analizza fino a \(Analisi.massimo) foto, le più recenti tra quelle che devi ancora guardare.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Avvia l'analisi") { analisi.avvia(lib.coda) }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
                .controlSize(.large)
            Spacer()
        }
        .padding(24)
    }

    private var avanzamento: some View {
        VStack(spacing: 16) {
            Spacer()
            ProgressView(value: analisi.progresso)
                .tint(.cyan)
            Text("Analizzo \(analisi.totale) foto… \(Int(analisi.progresso * 100))%")
                .foregroundStyle(.secondary)
            Text("Puoi chiudere questa finestra: l'analisi continua.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Annulla", role: .destructive) { analisi.annulla() }
            Spacer()
        }
        .padding(32)
    }

    private var risultati: some View {
        VStack(spacing: 0) {
            Picker("", selection: $scheda) {
                Text("Simili (\(analisi.gruppi.count))").tag(0)
                Text("Sfocate (\(analisi.sfocate.count))").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(16)

            ScrollView {
                if scheda == 0 { simili } else { sfocate }
            }

            Button { segna() } label: {
                Text(scelte.isEmpty ? "Nessuna foto selezionata"
                                    : "Segna \(scelte.count) foto da eliminare")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .controlSize(.large)
            .disabled(scelte.isEmpty)
            .padding(16)
        }
    }

    private var simili: some View {
        VStack(alignment: .leading, spacing: 18) {
            if analisi.gruppi.isEmpty {
                Text("Nessun gruppo di foto simili trovato.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
            } else {
                Text("In ogni gruppo la foto più nitida è contrassegnata dalla stella verde: le altre sono già selezionate. Tocca una foto per cambiare scelta.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(analisi.gruppi) { gruppo in
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(gruppo.assets.count) foto simili")
                        .font(.subheadline.weight(.semibold))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(gruppo.assets.enumerated()), id: \.element.localIdentifier) { i, a in
                                Miniatura(asset: a,
                                          selezionata: scelte.contains(a.localIdentifier),
                                          migliore: i == gruppo.migliore)
                                    .frame(width: 110)
                                    .onTapGesture { alterna(a) }
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var sfocate: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("In ordine dalla più sfocata. Tocca per selezionare quelle da eliminare.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
            LazyVGrid(columns: colonneGriglia, spacing: 6) {
                ForEach(analisi.sfocate, id: \.localIdentifier) { a in
                    Miniatura(asset: a, selezionata: scelte.contains(a.localIdentifier))
                        .onTapGesture { alterna(a) }
                }
            }
            .padding(.horizontal, 8)
        }
    }

    private func alterna(_ asset: PHAsset) {
        let id = asset.localIdentifier
        if scelte.contains(id) { scelte.remove(id) } else { scelte.insert(id) }
    }

    private func segna() {
        var unici: [String: PHAsset] = [:]
        for a in analisi.gruppi.flatMap({ $0.assets }) + analisi.sfocate
        where scelte.contains(a.localIdentifier) {
            unici[a.localIdentifier] = a
        }
        lib.marca(Array(unici.values))
        analisi.rimuovi(Set(unici.keys))
        scelte = []
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: - Griglia

struct GrigliaView: View {
    @EnvironmentObject var lib: Libreria
    @Environment(\.dismiss) private var dismiss
    @State private var scelte: Set<String> = []

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    LazyVGrid(columns: colonneGriglia, spacing: 6) {
                        ForEach(lib.coda.prefix(800), id: \.localIdentifier) { a in
                            Miniatura(asset: a, selezionata: scelte.contains(a.localIdentifier))
                                .onTapGesture {
                                    let id = a.localIdentifier
                                    if scelte.contains(id) { scelte.remove(id) } else { scelte.insert(id) }
                                }
                        }
                    }
                    .padding(8)
                }
                Button {
                    lib.marca(lib.coda.filter { scelte.contains($0.localIdentifier) })
                    scelte = []
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } label: {
                    Text(scelte.isEmpty ? "Tocca le foto da eliminare"
                                        : "Segna \(scelte.count) foto da eliminare")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.large)
                .disabled(scelte.isEmpty)
                .padding(16)
            }
            .navigationTitle("Griglia")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Chiudi") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Riepilogo ed eliminazione

struct RiepilogoView: View {
    @EnvironmentObject var lib: Libreria
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if lib.daEliminare.isEmpty {
                    Spacer()
                    Text("Nessuna foto selezionata").foregroundStyle(.secondary)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: colonneGriglia, spacing: 6) {
                            ForEach(lib.daEliminare, id: \.localIdentifier) { asset in
                                Miniatura(asset: asset, selezionata: false)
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
                        Text("Elimina \(lib.daEliminare.count) foto · libera \(Cache.testo(lib.liberabile))")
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
