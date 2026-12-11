//
//  ViewsDinners.swift
//  10PM Supper Club
//
//  Every Volume's dinners in one gallery (newest Volume first, each under its label) or on a
//  dark map of the city; a dinner's page (cover and photos, where it ranks for the club and for
//  each of you, everyone's category scores, note and best dish, guests' average, the address);
//  adding a dinner (find it with Apple Maps, pick the date and who was there, add a cover); and
//  a guest's own scores. Only members add, edit, rank and write notes; guests look, and score
//  dinners the club has rated.
//

import MapKit
import PhotosUI
import SwiftUI

// MARK: - Dinners

struct DinnersView: View {
    @Environment(ClubStore.self) private var store
    @State private var showsMap = false
    @State private var adding = false

    var body: some View {
        ClubPage(title: "Dinners", showsVolumeSwitcher: false) {
            Group {
                if showsMap {
                    DinnerMap(dinners: store.dinnersByVolume.flatMap { $0.dinners })
                } else {
                    ScrollView {
                        let sections = store.dinnersByVolume
                        if sections.isEmpty {
                            EmptyState(title: "The table's set",
                                       message: store.isMember ? "Add the club's first dinner." : "The club hasn't been out yet.")
                                .padding(.top, 60)
                        }
                        // Every Volume in one scroll, newest first, each under its own label.
                        LazyVStack(spacing: 0) {
                            ForEach(sections) { section in
                                VolumeSection(volume: section.volume, dinners: section.dinners)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 32)
                    }
                }
            }
            .navigationDestination(for: Dinner.self) { DinnerDetailView(dinnerID: $0.id) }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        withAnimation(.snappy) { showsMap.toggle() }
                    } label: {
                        Image(systemName: showsMap ? "square.grid.2x2" : "map")
                    }
                    .accessibilityLabel(showsMap ? "Show as gallery" : "Show on map")
                    if store.isMember {
                        Button { adding = true } label: { Image(systemName: "plus") }
                            .accessibilityLabel("Add a dinner")
                    }
                }
            }
            .sheet(isPresented: $adding) { AddDinnerView() }
        }
    }
}

/// One Volume's dinners in the gallery: its label between thin rules, then its tiles.
private struct VolumeSection: View {
    let volume: Volume
    let dinners: [Dinner]
    @Environment(ClubStore.self) private var store

    var body: some View {
        // The club's rank within this Volume, for the dinners someone has placed.
        let ranks: [String: Int] = Dictionary(uniqueKeysWithValues: store.standings(in: volume).enumerated()
            .compactMap { index, row -> (String, Int)? in row.average == nil ? nil : (row.dinner.id, index + 1) })
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                Rectangle().fill(Club.hairline).frame(height: 1)
                SpacedCaps(text: "\(volume.title) · \(String(volume.year))", size: 11, color: Club.cream)
                    .fixedSize()
                Rectangle().fill(Club.hairline).frame(height: 1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(volume.title), \(String(volume.year))")
            .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(dinners) { dinner in
                    NavigationLink(value: dinner) { DinnerTile(dinner: dinner, rank: ranks[dinner.id]) }
                        .buttonStyle(.plain)
                }
            }
        }
        .padding(.top, 22)
        .padding(.bottom, 10)
    }
}

private struct DinnerTile: View {
    let dinner: Dinner
    /// The club's rank in the dinner's Volume, once someone has placed it.
    let rank: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DinnerCover(dinner: dinner)
                .frame(height: 130)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .topLeading) {
                    if let rank {
                        Text("\(rank)")
                            .font(Club.serif(16))
                            .foregroundStyle(Club.black)
                            .frame(width: 28, height: 28)
                            .background(Club.cream, in: Circle())
                            .padding(10)
                    }
                }
            VStack(alignment: .leading, spacing: 4) {
                Text(dinner.name)
                    .font(Club.serif(17))
                    .foregroundStyle(Club.cream)
                    .lineLimit(1)
                SpacedCaps(text: dinner.date.shortDay, size: 9)
            }
            .padding(12)
        }
        .clubCard()
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct DinnerMap: View {
    let dinners: [Dinner]
    @State private var selected: String?

    var body: some View {
        Map(selection: $selected) {
            ForEach(dinners.filter(\.hasLocation)) { dinner in
                Annotation(dinner.name, coordinate: CLLocationCoordinate2D(latitude: dinner.latitude!, longitude: dinner.longitude!)) {
                    NavigationLink(value: dinner) {
                        Image(systemName: "fork.knife")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Club.black)
                            .frame(width: 30, height: 30)
                            .background(Club.cream, in: Circle())
                    }
                }
                .tag(dinner.id)
            }
        }
        .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
        .colorScheme(.dark)
    }
}

// MARK: - A dinner

struct DinnerDetailView: View {
    let dinnerID: String
    @Environment(ClubStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editingReview = false
    @State private var editingGuestScores = false
    @State private var pickedPhotos: [PhotosPickerItem] = []
    @State private var confirmDelete = false

    var body: some View {
        if let dinner = store.dinner(dinnerID) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    DinnerCover(dinner: dinner)
                        .frame(height: 280)
                        .frame(maxWidth: .infinity)
                        .overlay {
                            LinearGradient(colors: [.clear, Club.black.opacity(0.95)], startPoint: .center, endPoint: .bottom)
                        }
                        .overlay(alignment: .bottomLeading) {
                            VStack(alignment: .leading, spacing: 8) {
                                SpacedCaps(text: dinner.date.longDay, size: 10, color: Club.cream.opacity(0.85))
                                Text(dinner.name)
                                    .font(Club.serif(36))
                                    .foregroundStyle(Club.cream)
                                if !dinner.subtitle.isEmpty {
                                    SpacedCaps(text: dinner.subtitle, size: 10)
                                }
                            }
                            .padding(20)
                        }

                    rankings(dinner).padding(.horizontal, 16)
                    ScoresCard(dinner: dinner) {
                        if store.isMember { editingReview = true } else { editingGuestScores = true }
                    }
                    .padding(.horizontal, 16)
                    reviews(dinner).padding(.horizontal, 16)
                    photos(dinner)
                    details(dinner).padding(.horizontal, 16)
                }
                .padding(.bottom, 40)
            }
            .ignoresSafeArea(edges: .top)
            .background(Club.black.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if store.isMember {
                            Button { editingReview = true } label: { Label("My Scores & Notes", systemImage: "square.and.pencil") }
                        }
                        Link(destination: Support.reportURL(about: dinner)) {
                            Label("Report a Problem", systemImage: "exclamationmark.bubble")
                        }
                        if store.isMember {
                            Button(role: .destructive) { confirmDelete = true } label: { Label("Delete Dinner", systemImage: "trash") }
                        }
                    } label: { Image(systemName: "ellipsis") }
                }
            }
            .confirmationDialog("Delete \(dinner.name) for everyone?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete Dinner", role: .destructive) {
                    store.delete(dinner)
                    dismiss()
                }
            }
            .sheet(isPresented: $editingReview) { ReviewEditor(dinner: dinner) }
            .sheet(isPresented: $editingGuestScores) { GuestScoreEditor(dinner: dinner) }
            .onChange(of: pickedPhotos) { _, items in
                guard !items.isEmpty else { return }
                Task {
                    var jpegs: [Data] = []
                    for item in items {
                        if let data = try? await item.loadTransferable(type: Data.self), let jpeg = Self.jpeg(data) { jpegs.append(jpeg) }
                    }
                    pickedPhotos = []
                    await store.addPhotos(jpegs, to: dinner.id)
                }
            }
        } else {
            EmptyState(title: "Dinner removed", message: "Someone deleted this dinner.")
        }
    }

    /// Photos are shrunk to 1600 px on the long side, so they upload quickly.
    static func jpeg(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let scale = min(1, 1600 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let resized = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        return resized.jpegData(compressionQuality: 0.8)
    }

    @ViewBuilder
    private func rankings(_ dinner: Dinner) -> some View {
        // Its own Volume's order, whichever Volume the other tabs are on.
        let rows = store.standings(in: dinner.volume)
        let index = rows.firstIndex { $0.dinner.id == dinner.id }
        let row = index.map { rows[$0] }
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                SpacedCaps(text: "Club rank", size: 10)
                Spacer()
                if let index, row?.average != nil {
                    Text("#\(index + 1)")
                        .font(Club.serif(28))
                        .foregroundStyle(Club.cream)
                    // Of the ranked ones (they come first): dinners nobody has placed don't count.
                    Text("of \(rows.filter { $0.average != nil }.count)")
                        .font(Club.italic(15))
                        .foregroundStyle(Club.muted)
                } else {
                    Text("Not ranked yet").font(Club.italic(16)).foregroundStyle(Club.muted)
                }
            }
            Divider().overlay(Club.hairline)
            HStack(spacing: 0) {
                ForEach(store.members.filter { dinner.attendeeIDs.contains($0.id) }) { member in
                    VStack(spacing: 6) {
                        MemberBadge(member: member, size: 34, isMe: member.id == store.meID)
                        Text(row?.positions[member.id].map { "\($0)" } ?? "–")
                            .font(Club.serif(20))
                            .foregroundStyle(Club.cream)
                        SpacedCaps(text: member.id == store.meID ? "You" : member.firstName, size: 8.5)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(18)
        .clubCard()
    }

    @ViewBuilder
    private func reviews(_ dinner: Dinner) -> some View {
        let reviews = store.reviews(for: dinner.id)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SpacedCaps(text: "Notes from the table", size: 10)
                Spacer()
                if store.isMember {
                    Button { editingReview = true } label: {
                        SpacedCaps(text: store.review(by: store.meID, of: dinner.id)?.hasWords == true ? "Edit mine" : "Add mine",
                                   size: 9.5, color: Club.cream)
                    }
                }
            }
            if reviews.isEmpty {
                Text(store.isMember ? "No notes yet. What was the dish of the night?" : "No notes from the table yet.")
                    .font(Club.italic(16))
                    .foregroundStyle(Club.muted)
            }
            ForEach(reviews) { review in
                HStack(alignment: .top, spacing: 12) {
                    MemberBadge(member: store.member(review.memberID), size: 30, isMe: review.memberID == store.meID)
                    VStack(alignment: .leading, spacing: 6) {
                        if !review.bestDish.isEmpty {
                            HStack(spacing: 6) {
                                SpacedCaps(text: "Best", size: 8.5, color: Club.faint)
                                Text(review.bestDish).font(Club.serif(16)).foregroundStyle(Club.cream)
                            }
                        }
                        if !review.note.isEmpty {
                            Text("“\(review.note)”").font(Club.italic(16)).foregroundStyle(Club.cream.opacity(0.85))
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .clubCard()
                .contextMenu {
                    if review.memberID != store.meID, let author = store.member(review.memberID) {
                        Link(destination: Support.reportURL(about: dinner, note: review, by: author)) {
                            Label("Report This Note", systemImage: "exclamationmark.bubble")
                        }
                        Button(role: .destructive) { store.block(author.id) } label: {
                            Label("Block \(author.firstName)", systemImage: "hand.raised")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func photos(_ dinner: Dinner) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SpacedCaps(text: "Photos", size: 10)
                Spacer()
                if store.isMember {
                    PhotosPicker(selection: $pickedPhotos, maxSelectionCount: 10, matching: .images) {
                        SpacedCaps(text: "Add", size: 9.5, color: Club.cream)
                    }
                }
            }
            .padding(.horizontal, 16)
            if dinner.photoIDs.isEmpty {
                Text(store.isMember ? "Add photos from the night." : "No photos yet.")
                    .font(Club.italic(16))
                    .foregroundStyle(Club.muted)
                    .padding(.horizontal, 16)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(dinner.photoIDs, id: \.self) { id in
                            PhotoThumb(photoID: id)
                                .frame(width: 150, height: 190)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    @ViewBuilder
    private func details(_ dinner: Dinner) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SpacedCaps(text: "The spot", size: 10)
            if dinner.hasLocation {
                let coordinate = CLLocationCoordinate2D(latitude: dinner.latitude!, longitude: dinner.longitude!)
                Map(initialPosition: .camera(MapCamera(centerCoordinate: coordinate, distance: 1200))) {
                    Marker(dinner.name, coordinate: coordinate).tint(Club.cream)
                }
                .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
                .colorScheme(.dark)
                .frame(height: 160)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .allowsHitTesting(false)
            }
            if !dinner.address.isEmpty {
                Button {
                    openInMaps(dinner)
                } label: {
                    HStack {
                        Text(dinner.address).font(Club.serif(16)).foregroundStyle(Club.cream)
                        Spacer()
                        Image(systemName: "arrow.up.right").foregroundStyle(Club.muted)
                    }
                    .padding(14)
                    .clubCard()
                }
                .buttonStyle(.plain)
            }
            if let adder = store.member(dinner.addedBy) {
                Text("Added by \(adder.firstName)")
                    .font(Club.italic(14))
                    .foregroundStyle(Club.faint)
            }
        }
    }

    private func openInMaps(_ dinner: Dinner) {
        var components = URLComponents(string: "https://maps.apple.com/")!
        components.queryItems = [URLQueryItem(name: "q", value: dinner.name), URLQueryItem(name: "address", value: dinner.address)]
        if let url = components.url { UIApplication.shared.open(url) }
    }
}

private struct PhotoThumb: View {
    let photoID: String
    @Environment(ClubStore.self) private var store
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            Club.raised
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if failed {
                Image(systemName: "photo").foregroundStyle(Club.faint)
            } else {
                ProgressView().tint(Club.muted)
            }
        }
        .clipped()
        .task {
            image = await store.image(photoID)
            failed = image == nil
        }
    }
}

private struct ReviewEditor: View {
    let dinner: Dinner
    @Environment(ClubStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var note = ""
    @State private var bestDish = ""
    @State private var scores: [ScoreCategory: Double] = [:]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ScoreEditor(scores: $scores)
                } header: {
                    Text("Your scores")
                } footer: {
                    Text("Out of 10, in half points. They're yours alone: they don't change the club's ranking.")
                }
                Section("Best dish") {
                    TextField("The one you'd order again", text: $bestDish)
                        .font(Club.serif(18))
                }
                Section("Your note") {
                    TextField("How was the night?", text: $note, axis: .vertical)
                        .font(Club.italic(17))
                        .lineLimit(3...8)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Club.black)
            .navigationTitle("My Take")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.saveMyReview(of: dinner.id, note: note, bestDish: bestDish, scores: scores)
                        dismiss()
                    }
                }
            }
            .onAppear {
                let mine = store.review(by: store.meID, of: dinner.id)
                note = mine?.note ?? ""
                bestDish = mine?.bestDish ?? ""
                scores = mine?.scores ?? [:]
            }
        }
        .presentationDetents([.large])
    }
}

/// A guest's own scores for a dinner the club has rated.
private struct GuestScoreEditor: View {
    let dinner: Dinner
    @Environment(ClubStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var scores: [ScoreCategory: Double] = [:]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ScoreEditor(scores: $scores)
                } header: {
                    Text("Your scores")
                } footer: {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Out of 10, in half points. Yours count toward the guest average, shown apart from the club's.")
                        Text("By saving, you agree to the [Terms](\(Support.termsURL.absoluteString)): nothing offensive, abusive or unlawful.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Club.black)
            .navigationTitle(dinner.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.saveMyGuestScores(of: dinner.id, scores: scores)
                        dismiss()
                    }
                }
            }
            .onAppear { scores = store.myGuestReview(of: dinner.id)?.scores ?? [:] }
        }
        .presentationDetents([.large])
    }
}

// MARK: - Adding a dinner

struct AddDinnerView: View {
    @Environment(ClubStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var search = RestaurantSearch()
    @State private var name = ""
    @State private var address = ""
    @State private var neighborhood = ""
    @State private var cuisine = ""
    @State private var coordinate: CLLocationCoordinate2D?
    @State private var date = Date()
    @State private var attendees: Set<String> = []
    @State private var cover: PhotosPickerItem?
    @State private var coverImage: UIImage?
    @State private var bestDish = ""
    @State private var note = ""
    @State private var scores: [ScoreCategory: Double] = [:]
    @State private var isSaving = false

    private static let firstDay = Calendar.current.date(from: DateComponents(year: Volume.firstYear, month: 1, day: 1)) ?? .distantPast

    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && !attendees.isEmpty && !isSaving }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Search restaurants", text: $search.query)
                        .font(Club.serif(18))
                        .autocorrectionDisabled()
                    ForEach(search.results.prefix(5), id: \.self) { result in
                        Button {
                            Task { await choose(result) }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.title).font(Club.serif(17)).foregroundStyle(Club.cream)
                                Text(result.subtitle).font(.caption).foregroundStyle(Club.muted)
                            }
                        }
                    }
                } header: {
                    Text("Find it")
                }

                Section("The dinner") {
                    TextField("Restaurant", text: $name).font(Club.serif(18))
                    TextField("Neighborhood", text: $neighborhood)
                    TextField("Cuisine", text: $cuisine)
                    // The date decides the Volume: Volume I is 2025.
                    DatePicker("Date", selection: $date, in: Self.firstDay..., displayedComponents: .date)
                    SpacedCaps(text: "\(Volume.of(date).title) · \(String(Volume.of(date).year))", size: 10)
                    if !address.isEmpty {
                        Text(address).font(.footnote).foregroundStyle(Club.muted)
                    }
                }

                Section("Who was there") {
                    ForEach(store.members) { member in
                        Button {
                            if attendees.contains(member.id) { attendees.remove(member.id) } else { attendees.insert(member.id) }
                        } label: {
                            HStack {
                                MemberBadge(member: member, size: 28, isMe: member.id == store.meID)
                                Text(member.id == store.meID ? "\(member.name) (you)" : member.name)
                                    .foregroundStyle(Club.cream)
                                Spacer()
                                Image(systemName: attendees.contains(member.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(attendees.contains(member.id) ? Club.cream : Club.faint)
                            }
                        }
                    }
                }

                Section("Cover photo") {
                    PhotosPicker(selection: $cover, matching: .images) {
                        if let coverImage {
                            Image(uiImage: coverImage)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 160)
                                .frame(maxWidth: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        } else {
                            Label("Choose a photo", systemImage: "photo")
                        }
                    }
                }

                Section("Your scores (optional)") {
                    ScoreEditor(scores: $scores)
                }

                Section("Your take (optional)") {
                    TextField("Best dish", text: $bestDish)
                    TextField("A note on the night", text: $note, axis: .vertical).lineLimit(2...5)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Club.black)
            .navigationTitle("New Dinner")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { Task { await save() } }.disabled(!canSave)
                }
            }
            .onAppear { attendees = Set(store.members.map(\.id)) }
            .onChange(of: cover) { _, item in
                Task {
                    guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
                    coverImage = UIImage(data: data)
                }
            }
        }
    }

    private func choose(_ result: MKLocalSearchCompletion) async {
        guard let item = await search.details(for: result) else {
            name = result.title
            return
        }
        name = item.name ?? result.title
        let placemark = item.placemark
        let street = [placemark.subThoroughfare, placemark.thoroughfare].compactMap { $0 }.joined(separator: " ")
        address = [street, placemark.locality ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
        neighborhood = placemark.subLocality ?? neighborhood
        if let category = item.pointOfInterestCategory { cuisine = Self.cuisineName(category) ?? cuisine }
        coordinate = placemark.coordinate
        search.query = ""
    }

    private static func cuisineName(_ category: MKPointOfInterestCategory) -> String? {
        switch category {
        case .bakery: return "Bakery"
        case .brewery: return "Brewery"
        case .cafe: return "Café"
        case .winery: return "Wine Bar"
        case .nightlife: return "Bar"
        default: return nil
        }
    }

    private func save() async {
        isSaving = true
        let dinner = Dinner(name: name.trimmingCharacters(in: .whitespaces), address: address,
                            neighborhood: neighborhood, cuisine: cuisine, date: date,
                            latitude: coordinate?.latitude, longitude: coordinate?.longitude,
                            attendeeIDs: store.members.map(\.id).filter(attendees.contains), addedBy: store.meID)
        store.save(dinner)
        if !bestDish.isEmpty || !note.isEmpty || !scores.isEmpty {
            store.saveMyReview(of: dinner.id, note: note, bestDish: bestDish, scores: scores)
        }
        if let cover, let data = try? await cover.loadTransferable(type: Data.self), let jpeg = DinnerDetailView.jpeg(data) {
            await store.addPhotos([jpeg], to: dinner.id)
        }
        isSaving = false
        dismiss()
    }
}

/// Apple Maps search for restaurants as you type.
@Observable
final class RestaurantSearch: NSObject, MKLocalSearchCompleterDelegate {
    var query = "" {
        didSet { completer.queryFragment = query }
    }
    private(set) var results: [MKLocalSearchCompletion] = []
    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = .pointOfInterest
        completer.pointOfInterestFilter = MKPointOfInterestFilter(including: [.restaurant, .cafe, .bakery, .brewery, .winery, .nightlife])
        // Around New York City unless told otherwise.
        completer.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 40.73, longitude: -73.99),
                                              latitudinalMeters: 30_000, longitudinalMeters: 30_000)
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let results = completer.results
        Task { @MainActor in self.results = query.isEmpty ? [] : results }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {}

    func details(for completion: MKLocalSearchCompletion) async -> MKMapItem? {
        try? await MKLocalSearch(request: MKLocalSearch.Request(completion: completion)).start().mapItems.first
    }
}
