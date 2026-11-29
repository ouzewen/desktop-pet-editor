import AppKit
import SwiftUI
import WebKit

struct AppearanceOption: Decodable {
    let id: String
    let name: String
    let colors: [String]?
    var accessoryCategory: String? = nil
    var accessorySide: String? = nil
}

struct AppearancePreset: Decodable {
    let id: String
    let name: String
    let frame: String
    let palette: String?
    let colors: [String]?
    let naturalSwatches: [String: String]?
}

struct FurPatch: Codable, Identifiable, Equatable {
    var id: String
    var preset: String
    var shape: String
    var x: Int
    var y: Int
    var width: Int
    var height: Int
    var color: String
    var flipped: Bool
    var joinChin: Bool?

    init(preset: FurPatchPreset) {
        id = UUID().uuidString
        self.preset = preset.id
        shape = preset.shapes[0].id
        x = preset.x
        y = preset.y
        width = preset.width
        height = preset.height
        color = preset.color
        flipped = false
    }

    var config: [String: Any] {
        var fields: [String: Any] = ["id": id, "preset": preset, "shape": shape, "x": x, "y": y,
                                     "width": width, "height": height, "color": color, "flipped": flipped]
        if let joinChin { fields["joinChin"] = joinChin }
        return fields
    }
}

struct FurPatchPreset: Decodable, Identifiable {
    let id: String
    let name: String
    let part: String
    let x: Int
    let y: Int
    let width: Int
    let height: Int
    let color: String
    let shapes: [Shape]
    let mirror: String?

    struct Shape: Decodable, Identifiable {
        let id: String
        let name: String
    }
}

struct FurPatchBounds: Decodable {
    let x: Int
    let y: Int
    let width: Int
    let height: Int
}

struct FurPatchDimensions: Decodable {
    let min: Int
    let max: Int

    var range: ClosedRange<Int> { min...max }
}

struct AppearanceCatalog: Decodable {
    let fieldsByFrame: [String: [String: [AppearanceOption]]]
    let presets: [AppearancePreset]
    let coatCards: [String: [AppearanceOption]]
    let workbenchCoatCards: [String: [AppearanceOption]]?
    let markingRegionsByPalette: [String: [MarkingRegion]]
    let nativePaleInCoatDistribution: [String: NativePaleDistribution]?
    let coatBaseColorsByPalette: [String: [AppearanceOption]]?
    let calicoLegacyCoverageNames: [String: String]?
    let photoEarMarks: [String: [AppearanceOption]]
    let photoEarPigments: [AppearanceOption]
    let furPatchPresets: [FurPatchPreset]
    let furPatchBounds: [String: FurPatchBounds]
    let furPatchDimensions: FurPatchDimensions
    let furPatchLimit: Int

    func matchingPreset(_ config: [String: Any]) -> String? {
        let candidates = presets.filter { $0.frame == config["frame"] as? String }
        if let breed = config["breed"] as? String,
           let saved = candidates.first(where: { $0.id == breed }) {
            return saved.id
        }
        if let palette = config["palette"] as? String,
           let match = candidates.first(where: { $0.palette == palette }) {
            return match.id
        }
        if let name = config["name"] as? String {
            return candidates.first { $0.name == name }?.id
        }
        return nil
    }
}

struct AppearanceThumbnails {
    let breeds: [String: NSImage]
    let parts: [String: [String: NSImage]]

    init(data: Data) throws {
        struct PNGs: Decodable {
            let breeds: [String: Data]
            let parts: [String: [String: Data]]
        }
        let pngs = try JSONDecoder().decode(PNGs.self, from: data)
        breeds = pngs.breeds.compactMapValues(NSImage.init(data:))
        parts = pngs.parts.mapValues { $0.compactMapValues(NSImage.init(data:)) }
    }
}

enum TypingSyncStatus {
    case off, needsPermission, unavailable, active

    var text: String {
        switch self {
        case .off: return "打字监听已关闭"
        case .needsPermission: return "打字功能等待输入监控权限"
        case .unavailable: return "输入监控暂未连接"
        case .active: return "输入监控已连接"
        }
    }
}

enum CustomAppearanceMode: String {
    case patches, brush
}

final class WorkbenchState: ObservableObject {
    @Published var catalog: AppearanceCatalog?
    @Published var thumbnails: AppearanceThumbnails?
    @Published private var accessoryOwnership = AccessoryOwnership.load()
    @Published private(set) var accessoryThumbnails: [String: NSImage] = [:]

    var accessoryDirectory: [AccessoryShopItem] {
        catalog.map(AccessoryShopItem.directory(from:)) ?? []
    }

    func ownsAccessory(_ id: String) -> Bool {
        AccessoryShopItem.builtIn.contains(id) || accessoryOwnership.ids.contains(AccessoryShopItem.ownershipID(id))
    }

    func acquireAccessory(_ id: String) {
        guard accessoryDirectory.contains(where: { $0.id == id }) else { return }
        grantAccessories([id])
    }

    func recognizeLegacyAccessories(_ configs: [[String: Any]]) {
        let compatible = configs.reduce(into: Set<String>()) { ids, config in
            ids.formUnion(AccessoryShopItem.legacyOwnership(in: config))
        }
        grantAccessories(compatible.intersection(accessoryDirectory.map(\.id)))
    }

    private func grantAccessories(_ ids: Set<String>) {
        guard !ids.isSubset(of: accessoryOwnership.ids) else { return }
        accessoryOwnership.ids.formUnion(ids)
        accessoryOwnership.save()
    }

    @MainActor
    func loadAccessoryThumbnails() async {
        guard accessoryDirectory.contains(where: { accessoryThumbnails[$0.id] == nil }) else { return }
        let images = await renderAccessoryThumbnails()
        for item in accessoryDirectory {
            if let image = images[item.id] ?? (item.id == "A07" ? images["A06"] : nil) {
                accessoryThumbnails[item.id] = image
            }
        }
    }
    @Published var coatOverlayRevision = 0
    @Published var appearance: [String: String] = [:]
    @Published var coatEditorMode: CoatEditorMode = .flowers

    var offersCoatLayers: Bool { coatEditorMode != .flowers }
    var offersLocalCoatDistribution: Bool { coatEditorMode == .local || coatEditorMode == .body }
    @Published private(set) var furPatches: [FurPatch] = []
    @Published private(set) var selectedFurPatchID: String?

    var selectedFurPatch: FurPatch? {
        furPatches.first { $0.id == selectedFurPatchID }
    }
    @Published var preset = "preset_cat_orange"
    @Published var choosingBreed = false
    @Published var action = "sit"
    @Published var petSize = DesktopPetSize.defaultValue
    @Published var visible = true
    @Published var temporarilyHidden = false
    var petIsVisible: Bool { visible && !temporarilyHidden }
    @Published var eyeFollow = true
    @Published var message = ""
    @Published var applying = false
    @Published var applyError: String?
    @Published private(set) var hasUnappliedAppearance = false
    @Published private(set) var applyConfirmed = false
    private var applyConfirmationExpiry: DispatchWorkItem?
    @Published var typingAnimationEnabled = false
    @Published var typingStatsEnabled = false
    @Published var typingStatus = TypingSyncStatus.off
    @Published var selectionTranslationEnabled = false
    @Published var translationNeedsPermission = false
    var needsKeyboardMonitoring: Bool { typingAnimationEnabled || typingStatsEnabled }
    @Published var customPresets: [CustomPresetInfo] = []
    @Published var customSelected: String?
    /// Purely descriptive; it never reaches the renderer or the pet config.
    @Published var gender: String {
        didSet { UserDefaults.standard.set(gender, forKey: "petGender") }
    }
    /// Descriptive only, like gender; never affects the renderer.
    @Published var mbti: String {
        didSet { UserDefaults.standard.set(mbti, forKey: "petMBTI") }
    }
    /// Descriptive only, like the name and gender; never reaches the renderer.
    @Published var birthDate: Date? {
        didSet {
            if let birthDate {
                UserDefaults.standard.set(birthDate.timeIntervalSince1970, forKey: "petBirthDate")
            } else {
                UserDefaults.standard.removeObject(forKey: "petBirthDate")
            }
        }
    }
    @Published var loadingCustom = false
    @Published var customMode: CustomAppearanceMode?
    @Published var pixelEditor: PixelEditorModel?
    @Published var editingCustom = false
    @Published var hasPendingBrush = false
    @Published var catPhotos: [CatPhotoInput?] = [nil, nil, nil]
    @Published var photoStatus = ""
    @Published var generatingPhoto = false
    @Published var hasPhotoResult = false
    @Published var photoEarMarks: [String: String] = [:]
    @Published var photoEarColors: [String: String] = [:]
    @Published var showsMeetingRecordings = false
    @Published var availableUpdateVersion: String?
    @Published var updateSessionInProgress = false
    @Published var checkUpdate: (() -> Void)?
    var installUpdate: () -> Void = {}
    var choosePreset: (String) -> Void = { _ in }
    var renderCoatThumbnails: () async -> [String: NSImage] = { [:] }
    var renderMarkingCards: (MarkingRegion) async -> MarkingCards? = { _ in nil }
    var renderCoatLayerCards: (CoatLayer) async -> [CoatLayerCard] = { _ in [] }
    var renderAccessoryThumbnails: () async -> [String: NSImage] = { [:] }
    var refresh: () -> Void = {}
    var apply: () -> Void = {}
    var reset: () -> Void = {}
    var setTypingAnimation: (Bool) -> Void = { _ in }
    var setTypingStats: (Bool) -> Void = { _ in }
    var setSelectionTranslation: (Bool) -> Void = { _ in }
    var openInputSettings: () -> Void = {}
    var openAccessibilitySettings: () -> Void = {}
    var setSize: (Double) -> Void = { _ in }
    var setVisibility: (Bool) -> Void = { _ in }
    var setEyeFollow: (Bool) -> Void = { _ in }
    @Published var renderingPreview = false
    @Published var exportingAppearance = false

    var canExportAppearance: Bool {
        catalog != nil && !renderingPreview && !exportingAppearance &&
            !choosingBreed && !loadingCustom && !editingCustom && !applying
    }

    var exportAppearance: () -> Void = {}
    var captureAppearance: (@escaping (Data?) -> Void) -> Void = { done in done(nil) }
    var changeCustomMode: (CustomAppearanceMode?, @escaping (Bool) -> Void) -> Void = { _, done in done(false) }
    var chooseCatPhoto: (Int) -> Void = { _ in }
    var generateFromCatPhoto: () -> Void = {}
    var saveCustomAppearance: (String, @escaping (Bool) -> Void) -> Void = { _, done in done(false) }
    var chooseCustom: (CustomPresetInfo) -> Void = { _ in }
    var clearCustom: () -> Void = {}
    var deleteCustom: (CustomPresetInfo) -> Void = { _ in }

    /// Draft of the name field; only 确认修改 writes it into the appearance.
    @Published var nameText: String = ""
    @Published var appliedProfileNameWasSet: Bool?
    var committedNameEdit = false
    var nameDirty = false

    var previewPetName: String {
        PetProfileName.displayName(appearance["name"],
                                   explicitlyNamed: committedNameEdit ? true : appliedProfileNameWasSet,
                                   presetNames: catalog?.presets.map(\.name) ?? [])
    }

    static let genders = ["none", "♂", "♀"]
    static let mbtiTypes = [
        "INTJ", "INTP", "ENTJ", "ENTP",
        "INFJ", "INFP", "ENFJ", "ENFP",
        "ISTJ", "ISFJ", "ESTJ", "ESFJ",
        "ISTP", "ISFP", "ESTP", "ESFP",
    ]

    init() {
        let saved = UserDefaults.standard.string(forKey: "petGender") ?? "none"
        gender = Self.genders.contains(saved) ? saved : "none"
        let savedMBTI = UserDefaults.standard.string(forKey: "petMBTI") ?? "none"
        mbti = Self.mbtiTypes.contains(savedMBTI) ? savedMBTI : "none"
        let stamp = UserDefaults.standard.double(forKey: "petBirthDate")
        birthDate = stamp > 0 ? Date(timeIntervalSince1970: stamp) : nil
    }

    func updateUnappliedAppearance(_ changed: Bool) {
        if hasUnappliedAppearance != changed { hasUnappliedAppearance = changed }
        if changed { clearApplyConfirmation() }
    }

    func confirmApply() {
        clearApplyConfirmation()
        message = ""
        applyConfirmed = true
        let expiry = DispatchWorkItem { [weak self] in self?.applyConfirmed = false }
        applyConfirmationExpiry = expiry
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: expiry)
    }

    func clearApplyConfirmation() {
        applyConfirmationExpiry?.cancel()
        if applyConfirmed { applyConfirmed = false }
    }

    func update(_ config: [String: Any]) {
        var fields = config.compactMapValues { $0 as? String }
        if config["profileNameWasSet"] as? Bool == false { fields["name"] = "" }
        appearance = fields
        let photoParts = config["photoCoatParts"] as? [String] ?? []
        photoEarMarks = ["left", "right"].reduce(into: [:]) { marks, side in
            marks[side] = photoParts.first { $0.hasPrefix("ear-\(side)-") }
        }
        photoEarColors = config["photoEarColors"] as? [String: String] ?? [:]
        selectedFurPatchID = nil
        if let raw = config["furPatches"], let data = try? JSONSerialization.data(withJSONObject: raw),
           let patches = try? JSONDecoder().decode([FurPatch].self, from: data) {
            furPatches = patches
        } else {
            furPatches = []
        }
        if !nameDirty { nameText = appearance["name", default: ""] }
        resetUnavailablePreview()
    }

    func furPatchPreset(_ id: String) -> FurPatchPreset? {
        catalog?.furPatchPresets.first { $0.id == id }
    }

    func selectFurPatch(_ id: String?) {
        selectedFurPatchID = id
        if id != nil { action = "sit" }
        refresh()
    }

    func addFurPatch(_ preset: FurPatchPreset) {
        guard let catalog, furPatches.count < catalog.furPatchLimit else { return }
        let patch = FurPatch(preset: preset)
        furPatches.append(patch)
        selectFurPatch(patch.id)
    }

    func adjustFurPatch(_ patch: FurPatch) {
        guard let index = furPatches.firstIndex(where: { $0.id == patch.id }),
              let catalog, let preset = furPatchPreset(patch.preset),
              let bounds = catalog.furPatchBounds[preset.part] else { return }
        var next = patch
        next.x = min(bounds.x + bounds.width, max(bounds.x, next.x))
        next.y = min(bounds.y + bounds.height, max(bounds.y, next.y))
        let dimensions = catalog.furPatchDimensions
        next.width = min(dimensions.max, max(dimensions.min, next.width))
        next.height = min(dimensions.max, max(dimensions.min, next.height))
        let previous = furPatches[index]
        guard next.x != previous.x || next.y != previous.y || next.width != previous.width
                || next.height != previous.height || next.color != previous.color
                || next.shape != previous.shape || next.flipped != previous.flipped else { return }
        furPatches[index] = next
        refresh()
    }

    func removeFurPatch(_ id: String) {
        furPatches.removeAll { $0.id == id }
        if selectedFurPatchID == id { selectedFurPatchID = furPatches.last?.id }
        refresh()
    }

    func mirrorFurPatch(_ patch: FurPatch) {
        guard let catalog, furPatches.count < catalog.furPatchLimit,
              let original = furPatchPreset(patch.preset) else { return }
        let oppositeID = original.mirror ?? original.id
        guard let opposite = furPatchPreset(oppositeID), let bounds = catalog.furPatchBounds[opposite.part] else { return }
        var copy = patch
        copy.id = UUID().uuidString
        copy.preset = opposite.id
        let x = opposite.id == original.id ? 302 - patch.x : opposite.x - (patch.x - original.x)
        copy.x = min(bounds.x + bounds.width, max(bounds.x, x))
        copy.flipped.toggle()
        furPatches.append(copy)
        selectFurPatch(copy.id)
    }

    func commitName() {
        let trimmed = String(nameText.prefix(8))
        nameText = trimmed
        appearance["name"] = trimmed
        if nameDirty { committedNameEdit = true }
        nameDirty = false
        refresh()
    }

    func resetUnavailablePreview() {
        if appearance["frame"] != "CAT" {
            if action == "typing-gentle" || action == "typing-fast" { action = "typing" }
            if action == "listening" { action = "sit" }
        }
    }
}

// MARK: - Swatches

private enum WBTheme {
    static func swatchColors(_ hexColors: [String]?) -> [Color] {
        (hexColors ?? []).compactMap { hex in
            guard hex.count == 7, hex.first == "#" else { return nil }
            return UInt32(hex.dropFirst(), radix: 16).map { Color(pixelHex: $0) }
        }
    }

    static func paletteColors(_ id: String, catalogColors: [String]?) -> [Color] {
        let colors = swatchColors(catalogColors)
        if !colors.isEmpty { return colors }
        switch id {
        case "C01": return [Color(pixelHex: 0xEFB373), Color(pixelHex: 0xFFFFFF)]
        case "C02": return [Color(pixelHex: 0x2E2E31), Color(pixelHex: 0xFFFFFF)]
        case "C03": return [Color(pixelHex: 0x2E2E31), Color(pixelHex: 0x996138), Color(pixelHex: 0xFFFFFF)]
        case "C04": return [Color(pixelHex: 0x996138), Color(pixelHex: 0xFFF6E8)]
        case "C05": return [Color(pixelHex: 0xF2D8A0), Color(pixelHex: 0xFFFFFF)]
        case "C06": return [Color(pixelHex: 0x8E949A), Color(pixelHex: 0xFFFFFF)]
        case "C07": return [Color(pixelHex: 0xC85A28), Color(pixelHex: 0xFFF3E6)]
        case "C08": return [Color(pixelHex: 0x232326), Color(pixelHex: 0x3D3D41)]
        default: return [Color(pixelHex: 0x9E9E9E)]
        }
    }
}

private struct PixelSwatch: View {
    let colors: [Color]
    var size: CGFloat = 14

    var body: some View {
        ZStack {
            ForEach(colors.indices, id: \.self) { index in
                Rectangle()
                    .fill(colors[index])
                    .frame(height: size / CGFloat(colors.count))
                    .offset(y: (CGFloat(index) - CGFloat(colors.count - 1) / 2) * (size / CGFloat(colors.count)))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 3))
    }
}

private struct ColorOptionLabel: View {
    let option: AppearanceOption
    let defaultSwatch: [Color]
    let palette: PixelPalette
    var size: CGFloat = 14

    var body: some View {
        let colors = WBTheme.swatchColors(option.colors)
        let swatch = colors.isEmpty ? defaultSwatch : colors
        HStack(spacing: 4) {
            Text(option.name)
            Spacer(minLength: 4)
            if !swatch.isEmpty {
                PixelSwatch(colors: swatch, size: size)
                    .accessibilityHidden(true)
            }
        }
    }
}

private struct PixelColorSelect: View {
    let title: String
    let options: [AppearanceOption]
    let defaultSwatch: [Color]
    let palette: PixelPalette
    @Binding var selection: String
    var mixedName: String? = nil
    var compact = false
    @State private var isPresented = false

    private var currentName: String {
        options.first { $0.id == selection }?.name ?? mixedName ?? options.first?.name ?? ""
    }

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: compact ? 6 : 4) {
                Text(currentName)
                if !compact { Spacer(minLength: 4) }
                PixelGlyph(kind: .chevron, color: palette.inkSoft, size: compact ? 8 : 10)
            }
            .padding(.horizontal, compact ? 0 : 8)
            .padding(.vertical, compact ? 0 : 5)
        }
        .workbenchButton(palette: palette)
        .fixedSize(horizontal: compact, vertical: true)
        .accessibilityLabel(title)
        .accessibilityValue(currentName)
        .popover(isPresented: $isPresented, arrowEdge: .top) {
            ViewThatFits(in: .vertical) {
                optionList.fixedSize(horizontal: false, vertical: true)
                ScrollView { optionList }
            }
            .frame(width: 186)
            .frame(maxHeight: 360)
            .background(palette.panel)
        }
    }

    private var optionList: some View {
        VStack(spacing: 5) {
            ForEach(options, id: \.id) { option in
                Button {
                    selection = option.id
                    isPresented = false
                } label: {
                    ColorOptionLabel(option: option, defaultSwatch: defaultSwatch, palette: palette)
                }
                .workbenchButton(palette: palette, selected: selection == option.id)
                .accessibilityAddTraits(selection == option.id ? .isSelected : [])
            }
        }
        .padding(10)
    }
}

private enum AppearancePage: String, CaseIterable {
    case coat = "毛色"
    case markings = "花纹"
    case face = "头部"
    case tail = "尾巴"
    case custom = "自定义外观"
    case photo = "照片生成"
}

enum MarkingRegion: String, CaseIterable, Decodable {
    case forehead = "foreheadMark"
    case cheek = "cheekMark"
    case body = "bodyMark"
    case tail = "tailMark"

    var title: String {
        switch self {
        case .forehead: return "额头纹"
        case .cheek: return "脸颊纹"
        case .body: return "身体纹"
        case .tail: return "尾巴纹"
        }
    }
}

struct MarkingCards: Decodable {
    let field: String
    let cards: [CoatLayerCard]
    let note: String?
}

enum CoatLayer: String, CaseIterable {
    case coverage = "coatCoverage"
    case faceCoverage = "coatFaceCoverage"
    case bodyCoverage = "coatBodyCoverage"
    case detail = "coatDetail"

    static let baseColorField = "coatBaseColor"
}

private enum CoatCoverageScope: String, CaseIterable {
    case face, body

    var title: String {
        switch self {
        case .face: return "头部"
        case .body: return "身体"
        }
    }

    var layer: CoatLayer {
        switch self {
        case .face: return .faceCoverage
        case .body: return .bodyCoverage
        }
    }
}

struct CoatLayerCard: Decodable, Identifiable {
    let id: String
    let name: String
    let png: Data
    let secondary: Bool?
    let selectionAlias: String?
    let preservesFace: Bool?
    let faceCoverage: String?
    let bodyCoverage: String?
}

enum CoatEditorMode: String {
    case flowers, whole, local, body
}

struct NativePaleDistribution: Decodable {
    let face: Bool
    let body: Bool
}

private struct CoatDistribution: Equatable {
    let whole: String?
    let face: String?
    let body: String?

    init(_ appearance: [String: String]) {
        whole = Self.override(appearance[CoatLayer.coverage.rawValue])
        face = Self.override(appearance[CoatLayer.faceCoverage.rawValue])
        body = Self.override(appearance[CoatLayer.bodyCoverage.rawValue])
    }

    init(preset: CoatLayerCard, currentFace: String?) {
        whole = preset.faceCoverage == nil && preset.bodyCoverage == nil ? Self.override(preset.id) : nil
        face = preset.preservesFace == true ? currentFace : Self.override(preset.faceCoverage)
        body = Self.override(preset.bodyCoverage)
    }

    private static func override(_ value: String?) -> String? {
        value == "native" ? nil : value
    }

    func hasPaleFur(native: NativePaleDistribution?) -> Bool {
        let inheritedPaleFace = whole == "low-white" || whole == "high-white" || (native?.face ?? true)
        let facePale = face.map { $0 != "face-none" } ?? inheritedPaleFace
        let bodyPale = body.map { $0 != "body-none" } ?? (whole != nil || (native?.body ?? true))
        return facePale || bodyPale
    }

    var localSummary: String {
        let labels = [
            "face-none": "脸部无底色", "face-chin": "小下巴", "face-muzzle": "窄口鼻",
            "face-wide": "宽口鼻", "face-left": "左脸浅底", "face-right": "右脸浅底",
            "face-mostly": "脸部近全浅底", "body-none": "身体无底色", "body-bib": "小胸斑", "body-shared-bib": "小胸斑",
            "body-bib-socks": "胸斑加短袜", "body-broad": "大片浅底", "body-mostly": "身体近全浅底",
            "body-socks": "短袜", "body-tall-socks": "高白袜", "body-no-socks": "净底无白袜",
            "body-point-chest": "奶油浅胸",
        ]
        return [face, body].compactMap { $0.flatMap { labels[$0] } }.joined(separator: " · ")
    }

    func matches(_ preset: CoatLayerCard) -> Bool {
        let target = Self(preset: preset, currentFace: face)
        // Both local shapes override the whole-cat coverage, even in older saves.
        if target.face != nil && target.body != nil {
            return face == target.face && body == target.body
        }
        return self == target
    }

    func write(to appearance: inout [String: String]) {
        appearance[CoatLayer.coverage.rawValue] = whole
        appearance[CoatLayer.faceCoverage.rawValue] = face
        appearance[CoatLayer.bodyCoverage.rawValue] = body
    }
}

private enum AppearanceThumbnail {
    case standard, coatHead, coatBody, markingDetail, markingWide, headPart

    var scale: CGFloat {
        switch self {
        case .standard: 1
        case .coatHead: 1.4
        case .coatBody: 1.5
        case .markingDetail: 1.2
        case .markingWide: 1.7
        case .headPart: 1.5
        }
    }

    // Anchor the head and torso within their existing padded 80×80 tiles.
    var center: UnitPoint {
        switch self {
        case .standard, .markingDetail, .markingWide, .headPart: .center
        case .coatHead: UnitPoint(x: 38.0 / 80, y: 42.0 / 80)
        case .coatBody: UnitPoint(x: 43.0 / 80, y: 36.0 / 80)
        }
    }
}

private struct AppearanceCardCheckmark: View {
    let accent: Color
    var ink: Color = .white
    let hidesWhenDisabled: Bool
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        if enabled || !hidesWhenDisabled {
            PixelGlyph(kind: .check, color: ink, size: 9)
                .frame(width: 17, height: 17)
                .background(WorkbenchSteppedShape().fill(accent))
                .padding(7)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

private struct AppearanceCardSize {
    let width: CGFloat
    let imageHeight: CGFloat
    let labelHeight: CGFloat = 20

    init(in viewport: CGSize) {
        width = max(1, ((viewport.width - 2 * WorkbenchLayout.columnGap) / 3).rounded(.down))
        // Use the same heights on every page and leave room for the two
        // flower rows and the collapsed distribution at the minimum height.
        let distributionHeight = WorkbenchLayout.coatSectionHeaderHeight
            + WorkbenchLayout.controlGap + WorkbenchLayout.tightGap
        let gridHeight = viewport.height - WorkbenchLayout.coatSectionHeaderHeight - distributionHeight
            - 2 * WorkbenchLayout.controlGap - WorkbenchLayout.detailBottomInset
        let insets = labelHeight + WorkbenchLayout.appearanceCardSpacing + 2 * WorkbenchLayout.appearanceCardPadding
        imageHeight = min(88, max(56, (gridHeight / 2 - insets).rounded(.down)))
    }

    var spriteSide: CGFloat { imageHeight - 10 }
    var rowHeight: CGFloat {
        imageHeight + labelHeight + WorkbenchLayout.appearanceCardSpacing + 2 * WorkbenchLayout.appearanceCardPadding
    }

    func columns(_ count: Int = 3) -> [GridItem] {
        Array(repeating: GridItem(.fixed(width), spacing: WorkbenchLayout.columnGap), count: count)
    }
}

private struct CoatThumbnailScope: Equatable {
    let preset: String
    let frame: String?
    let palette: String?
}

private struct CoatThumbnailKey: Equatable {
    let field: String
    let scope: CoatThumbnailScope
    let appearance: [String: String]
    let patches: [FurPatch]
    let overlayRevision: Int
    let retry: Int
}

private struct CoatThumbnailResult<Value> {
    let key: CoatThumbnailKey
    let value: Value?
    let failed: Bool

    init(key: CoatThumbnailKey, value: Value?, previous: Self?) {
        self.key = key
        self.value = value ?? previous?.retained(for: key)
        failed = value == nil
    }

    func retained(for request: CoatThumbnailKey) -> Value? {
        request.scope == key.scope ? value : nil
    }
}

private enum FacePart: String, CaseIterable {
    case ears = "耳朵"
    case eyes = "眼睛"
    case nose = "鼻子"
    case mouth = "嘴巴"
}

private enum EarEditScope: String, CaseIterable {
    case both, left, right

    var title: String {
        switch self {
        case .both: "双耳一起"
        case .left: "画面左耳"
        case .right: "画面右耳"
        }
    }

    var shapeKey: String { self == .both ? "ear" : rawValue + "Ear" }
}

private enum EyeEditScope: String, CaseIterable {
    case both, left, right

    var title: String {
        switch self {
        case .both: "双眼一起"
        case .left: "左眼"
        case .right: "右眼"
        }
    }
}

private struct PixelStatusBadge: View {
    let text: String
    let color: Color
    let palette: PixelPalette

    var body: some View {
        HStack(spacing: 5) {
            Rectangle().fill(color).frame(width: 6, height: 6)
            Text(text)
                .font(WorkbenchTypography.body())
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .accessibilityIdentifier("workbench-status")
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(color.opacity(0.16)))
    }
}

private struct PixelDivider: View {
    let palette: PixelPalette
    var body: some View {
        Rectangle()
            .fill(palette.borderSoft)
            .frame(height: 1)
    }
}

private struct SpritePreview: NSViewRepresentable {
    let web: WKWebView
    func makeNSView(context: Context) -> WKWebView { web }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

final class WorkbenchPreviewWebView: WKWebView {
    override var acceptsFirstResponder: Bool { false }
}

private enum PreviewBackdrop: String, CaseIterable, Identifiable {
    case warm, gray, light, dark

    var id: Self { self }

    var title: String {
        switch self {
        case .warm: "暖沙色"
        case .gray: "灰底"
        case .light: "浅底"
        case .dark: "深底"
        }
    }

    var color: Color {
        switch self {
        case .warm: Color(pixelHex: 0xF0E1CC)
        case .gray: Color(pixelHex: 0xC5CAD0)
        case .light: Color(pixelHex: 0xF2F1EE)
        case .dark: Color(pixelHex: 0x424853)
        }
    }

    var ditherColors: (light: Color, deep: Color) {
        switch self {
        case .warm: (Color(pixelHex: 0xE6CFB2), Color(pixelHex: 0xC4864D).opacity(0.52))
        case .gray: (Color(pixelHex: 0xB9C2CB), Color(pixelHex: 0xA5B1BF))
        case .light: (Color(pixelHex: 0xE1DED7), Color(pixelHex: 0xD0CABE))
        case .dark: (Color(pixelHex: 0x505865), Color(pixelHex: 0x606B7B))
        }
    }
}

// MARK: - Workbench

private struct FurPatchSelection: View {
    let patch: FurPatch
    let size: CGFloat
    let tint: Color
    let change: (FurPatch) -> Void
    @State private var start: FurPatch?

    private enum Handle: Hashable {
        case move, width, height, corner
    }

    var body: some View {
        let scale = size / 320
        let x = CGFloat(patch.x) * scale
        let y = CGFloat(patch.y) * scale
        let width = CGFloat(patch.width) * scale
        let height = CGFloat(patch.height) * scale
        ZStack(alignment: .topLeading) {
            Color.clear
                .allowsHitTesting(false)
            Rectangle()
                .fill(Color.white.opacity(0.001))
                .overlay(Rectangle().strokeBorder(tint, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                .frame(width: width, height: height)
                .position(x: x, y: y)
                .gesture(drag(.move))
                .accessibilityLabel("拖动斑块")
            handle(.width, at: CGPoint(x: x + width / 2, y: y), label: "调整宽度")
            handle(.height, at: CGPoint(x: x, y: y + height / 2), label: "调整高度")
            handle(.corner, at: CGPoint(x: x + width / 2, y: y + height / 2), label: "调整大小")
        }
        .frame(width: size, height: size)
    }

    private func handle(_ kind: Handle, at point: CGPoint, label: String) -> some View {
        Rectangle()
            .fill(tint)
            .overlay(Rectangle().strokeBorder(.white.opacity(0.85), lineWidth: 1))
            .frame(width: 7, height: 7)
            .frame(width: 14, height: 14)
            .contentShape(Rectangle())
            .position(x: min(size - 7, max(7, point.x)), y: min(size - 7, max(7, point.y)))
            .gesture(drag(kind))
            .accessibilityLabel(label)
    }

    private func drag(_ kind: Handle) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { drag in
                let origin = start ?? patch
                if start == nil { start = origin }
                var next = origin
                let dx = drag.translation.width * 320 / size
                let dy = drag.translation.height * 320 / size
                if kind == .move {
                    next.x += Int(dx.rounded())
                    next.y += Int(dy.rounded())
                } else {
                    if kind != .height { next.width += Int((2 * dx).rounded()) }
                    if kind != .width { next.height += Int((2 * dy).rounded()) }
                }
                change(next)
            }
            .onEnded { _ in start = nil }
    }
}

enum WorkbenchLayout {
    static let defaultSize = CGSize(width: 804, height: 520)
    static let minimumSize = CGSize(width: 780, height: 504)
    static let outerInset: CGFloat = 16
    static let titlebarInset: CGFloat = 6
    static let panelGap: CGFloat = 10
    static let controlGap: CGFloat = 8
    static let tightGap: CGFloat = 4
    static let columnGap: CGFloat = 16
    static let columnHeaderHeight: CGFloat = 30
    static let previewWidth: CGFloat = 280
    static let previewCanvasLimit: CGFloat = 248
    static let detailBottomInset: CGFloat = 6
    static let coatSectionHeaderHeight: CGFloat = 29
    static let appearanceCardPadding: CGFloat = 4
    static let appearanceCardSpacing: CGFloat = 3
}

struct WorkbenchView: View {
    private enum EditorPage {
        case appearance, wardrobe
    }

    @ObservedObject var state: WorkbenchState
    let preview: WKWebView
    let typingActivity: TypingActivity
    let meetingPage: ((PixelPalette) -> AnyView)?
    @AppStorage("workbenchTheme") private var workbenchTheme = WorkbenchTheme.sand
    @AppStorage(PetUserAddress.defaultsKey) private var savedUserAddress = ""
    @State private var userAddressDraft = ""
    @State private var isEditingUserAddress = false
    @State private var editorPage = EditorPage.appearance
    @State private var appearancePage = AppearancePage.coat
    @State private var customEditorStartFailed = false
    @State private var showingBreedPicker = false
    @State private var facePart = FacePart.ears
    @State private var earScope: EarEditScope?
    @State private var eyeScope: EyeEditScope?
    @State private var coatThumbnails: CoatThumbnailResult<[String: NSImage]>?
    @State private var coatCoverageScope: CoatCoverageScope = .face
    @State private var showingCoatDistribution = false
    @State private var previousWholeCoverage: String?
    @State private var expandedCoatLayers: Set<CoatLayer> = []
    @State private var markingRegion: MarkingRegion?
    @State private var markingThumbnails: [MarkingRegion: CoatThumbnailResult<MarkingCards>] = [:]
    @State private var coatLayerThumbnails: [CoatLayer: CoatThumbnailResult<[CoatLayerCard]>] = [:]
    @State private var coatThumbnailRetries: [String: Int] = [:]
    @State private var showingGuide = false
    @State private var showingAccessoryShop = false
    @State private var accessoryCategory: AccessoryCategory = .headwear
    @State private var showingFeedback = false
    @State private var appearanceCard: PetAppearanceShareCard?
    @State private var showingCardError = false
    @State private var feedbackDraft = FeedbackDraft()
    @State private var previewBackdrop = PreviewBackdrop.warm
    @State private var inspectingTransparency = false
    @State private var showingBackdropChoices = false
    @State private var showingProfile = false
    @State private var showingDesktopSettings = false
    @State private var showingTypingSummary = false
    @GestureState private var previewPressed = false

    private var palette: PixelPalette { workbenchTheme.appearancePalette }

    private var appearanceFields: [String: [AppearanceOption]] {
        let frame = state.appearance["frame", default: "CAT"]
        let group = frame == "CAT" && state.appearance["palette"] == "CC01" ? "CAT_ORANGE" : frame
        return state.catalog?.fieldsByFrame[group] ?? [:]
    }

    private var offersCoatLayers: Bool {
        state.appearance["frame"] == "CAT" && nativePaleInDistribution != nil && state.offersCoatLayers
    }

    private var systemColorScheme: ColorScheme {
        NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .dark : .light
    }

    private var checkerPalette: PixelPalette { .workbench(systemColorScheme) }

    private let dogFields = [
        ("ear", "耳朵"), ("muzzle", "嘴鼻"), ("tail", "尾巴"), ("pattern", "面部花纹"),
    ]
    private let fieldColumns = [
        GridItem(.flexible(), spacing: 10, alignment: .top),
        GridItem(.flexible(), spacing: 10, alignment: .top),
    ]
    private let presetColumns = [
        GridItem(.flexible(), spacing: 8, alignment: .top),
        GridItem(.flexible(), spacing: 8, alignment: .top),
        GridItem(.flexible(), spacing: 8, alignment: .top),
    ]

    private var visiblePresets: [AppearancePreset] {
        (state.catalog?.presets ?? []).filter { $0.frame == "CAT" }
    }

    private let typingActions = [("typing-gentle", "慢速"), ("typing-fast", "快速"), ("typing", "极速")]

    private var typingIsSelected: Bool { typingActions.contains { $0.0 == state.action } }

    private var typingActionTitle: String {
        guard typingIsSelected, let speed = typingActions.first(where: { $0.0 == state.action })?.1 else {
            return "打字"
        }
        return "打字 · \(speed)"
    }

    private func selectPreviewAction(_ action: String) {
        state.action = action
        state.refresh()
    }

    private var showsMeetingPage: Bool {
        meetingPage != nil && state.showsMeetingRecordings
    }

    private var showsEditor: Bool {
        !showingDesktopSettings && !showsMeetingPage
    }

    private var canStartCustomEditor: Bool {
        showsEditor && editorPage == .appearance && appearancePage == .custom && state.pixelEditor == nil &&
            state.canExportAppearance && appearanceCard == nil && !showingCardError
    }

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()
            VStack(spacing: WorkbenchLayout.controlGap) {
                if !showingDesktopSettings {
                    topBar
                }
                ZStack {
                    VStack(spacing: WorkbenchLayout.panelGap) {
                        HStack(alignment: .top, spacing: WorkbenchLayout.columnGap) {
                            previewPanel
                            detailPane
                        }
                        .frame(maxHeight: .infinity)
                        footer
                    }
                    .opacity(showsEditor ? 1 : 0)
                    .allowsHitTesting(showsEditor)
                    .accessibilityHidden(!showsEditor)
                    .disabled(!showsEditor)

                    if showingDesktopSettings {
                        desktopSettingsPage
                    } else if showsMeetingPage, let meetingPage {
                        PixelPanel(palette: palette, padding: 0) {
                            meetingPage(palette)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .padding(.horizontal, WorkbenchLayout.outerInset)
            .padding(.top, WorkbenchLayout.titlebarInset)
            .padding(.bottom, WorkbenchLayout.panelGap)
        }
        .font(WorkbenchTypography.body())
        .sheet(isPresented: $showingGuide) {
            WorkbenchGuideSheet(palette: palette, recordingAvailable: meetingPage != nil,
                                opensOnRecording: showsMeetingPage)
                .workbenchCompanionStyle(workbenchTheme)
        }
        .sheet(isPresented: $showingAccessoryShop) {
            AccessoryShopSheet(state: state, theme: workbenchTheme)
        }
        .sheet(isPresented: $showingFeedback) {
            FeedbackSheet(draft: $feedbackDraft, palette: palette)
                .workbenchCompanionStyle(workbenchTheme)
        }
        .sheet(item: $appearanceCard) { card in
            PetAppearanceCardSheet(card: card, palette: palette)
                .workbenchCompanionStyle(workbenchTheme)
        }
        .alert("无法生成小猫卡片", isPresented: $showingCardError) {
            Button("好", role: .cancel) {}
        } message: {
            Text("请等预览加载完成后再试。")
        }
        .workbenchCompanionStyle(workbenchTheme)
        .onChange(of: state.petSize) { state.setSize($0) }
        .onChange(of: canStartCustomEditor) { ready in
            if ready && !customEditorStartFailed { startCustomEditor() }
        }
    }

    private var topBar: some View {
        HStack(spacing: WorkbenchLayout.controlGap) {
            if meetingPage != nil {
                pageNavigation.fixedSize()
            }
            headerDragArea(height: meetingPage == nil ? 10 : 32)
            if showsMeetingPage {
                headerActions.fixedSize(horizontal: true, vertical: false)
            }
        }
        .background {
            if meetingPage != nil {
                palette.backgroundAlt.padding(.horizontal, -WorkbenchLayout.outerInset)
            }
        }
    }

    private func headerDragArea(height: CGFloat = 32) -> some View {
        Color.clear
            .frame(minWidth: 32, maxWidth: .infinity)
            .frame(height: height)
            .overlay { WindowDragArea() }
            .accessibilityHidden(true)
    }

    private var pageNavigation: some View {
        HStack(spacing: WorkbenchLayout.controlGap) {
            Button {
                state.showsMeetingRecordings = false
            } label: {
                entryLabel("工作台", glyph: .workbenchCat, selected: !showsMeetingPage)
            }
            .workbenchButton(palette: palette, selected: !showsMeetingPage)
            .keyboardShortcut("1", modifiers: .command)
            .help("工作台（⌘1）")
            .accessibilityAddTraits(showsMeetingPage ? [] : .isSelected)
            .accessibilityIdentifier("workbench-page-appearance")

            Button {
                state.showsMeetingRecordings = true
            } label: {
                entryLabel("会议录音", glyph: .workbenchRecord, selected: showsMeetingPage)
            }
            .workbenchButton(palette: palette, selected: showsMeetingPage)
            .keyboardShortcut("2", modifiers: .command)
            .help("会议录音（⌘2）")
            .accessibilityAddTraits(showsMeetingPage ? .isSelected : [])
            .accessibilityIdentifier("workbench-page-recording")
        }
    }

    private func entryLabel(_ title: String, glyph: PixelIconKind, selected: Bool = false, iconSize: CGFloat = 12) -> some View {
        HStack(spacing: 6) {
            PixelGlyph(kind: glyph, color: selected ? palette.accentDeep : palette.inkSoft, size: iconSize)
            Text(title)
        }
        .fixedSize()
    }

    private var headerActions: some View {
        let hasUpdate = state.availableUpdateVersion != nil
        return HStack(spacing: WorkbenchLayout.controlGap) {
            if let version = state.availableUpdateVersion {
                Text("发现新版 \(version)")
                    .font(WorkbenchTypography.supporting())
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 110)
                    .help("发现新版 \(version)")
                    .accessibilityIdentifier("workbench-available-update")
            }

            Button {
                if hasUpdate {
                    state.installUpdate()
                } else {
                    state.checkUpdate?()
                }
            } label: {
                entryLabel(hasUpdate ? "安装并重启" : "检查更新", glyph: hasUpdate ? .workbenchApply : .workbenchRefresh, iconSize: 16)
                    .frame(minHeight: 22)
            }
            .workbenchButton(palette: palette, prominent: hasUpdate)
            .disabled(state.updateSessionInProgress || (!hasUpdate && state.checkUpdate == nil))
            .accessibilityIdentifier(hasUpdate ? "workbench-install-update" : "workbench-check-update")
        }
    }

    private var helpMenu: some View {
        Menu {
            Button("查看使用说明") { showingGuide = true }
                .accessibilityIdentifier("workbench-open-guide")
            Button("意见反馈") { showingFeedback = true }
                .accessibilityIdentifier("workbench-feedback")
        } label: {
            HStack(spacing: 6) {
                Text("帮助")
                PixelGlyph(kind: .workbenchChevronDown, color: palette.inkSoft, size: 12)
            }
            .fixedSize()
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .workbenchButton(palette: palette, quiet: true)
        .fixedSize()
        .accessibilityIdentifier("workbench-help")
    }

    private var editingPreview: Bool {
        state.pixelEditor != nil || state.customMode == .patches
    }

    private var previewPanel: some View {
        VStack(alignment: .leading, spacing: WorkbenchLayout.controlGap) {
            HStack(spacing: 6) {
                PixelGlyph(kind: .workbenchImage, color: palette.inkSoft, size: 15)
                Text("预览").font(PixelFont.font(16))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("workbench-preview-heading")
                Spacer(minLength: 6)
                Button(action: makeAppearanceCard) {
                    entryLabel("分享", glyph: .workbenchShare)
                }
                .workbenchButton(palette: palette)
                .disabled(!state.canExportAppearance)
                .help("用当前预览生成可保存和分享的小猫卡片")
                .accessibilityIdentifier("preview-analysis")
            }
            .frame(height: WorkbenchLayout.columnHeaderHeight)

            VStack(spacing: 10) {
                HStack(spacing: WorkbenchLayout.controlGap) {
                    Button { showingProfile.toggle() } label: {
                        HStack(spacing: 6) {
                            Text(state.previewPetName)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            PixelGlyph(kind: .workbenchProfile, color: palette.inkSoft, size: 15)
                                .fixedSize()
                                .accessibilityHidden(true)
                        }
                    }
                    .workbenchButton(palette: palette)
                    .help("查看或编辑小猫档案")
                    .accessibilityLabel("\(state.previewPetName)的档案")
                    .accessibilityIdentifier("workbench-profile")
                    .layoutPriority(1)
                    .popover(isPresented: $showingProfile, arrowEdge: .bottom) {
                        namePanel.frame(width: 340).padding(10)
                    }
                    .onChange(of: showingProfile) { open in
                        if !open { discardUserAddressEdit() }
                    }
                    Spacer(minLength: 4)
                    previewBackdropControls.fixedSize()
                }
                .foregroundStyle(palette.ink)

                previewStage
            }
            .padding(12)
            .background {
                RoundedRectangle(cornerRadius: 16).fill(palette.panel)
                    .shadow(color: palette.shadow.opacity(0.13), radius: 9, y: 4)
            }
        }
        .foregroundStyle(palette.ink)
        .frame(width: WorkbenchLayout.previewWidth)
    }

    private var previewStage: some View {
        let editing = editingPreview
        return GeometryReader { geometry in
            let side = max(1, min(WorkbenchLayout.previewCanvasLimit, geometry.size.width, geometry.size.height))
            SpritePreview(web: preview)
                .frame(width: side, height: side)
                .accessibilityLabel("桌宠动作预览")
                .overlay {
                    if let editor = state.pixelEditor {
                        PixelDrawingCanvas(model: editor, side: side, palette: palette)
                    } else if state.customMode == .patches, let patch = state.selectedFurPatch, state.action == "sit" {
                        FurPatchSelection(patch: patch, size: side, tint: palette.accent,
                                          change: state.adjustFurPatch)
                            .id(patch.id)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(editing)
                .disabled(state.editingCustom || state.applying)
        }
        .background {
            if inspectingTransparency {
                PixelChecker(even: checkerPalette.panelAlt, odd: checkerPalette.panelDeep, cell: 12)
            } else {
                previewBackdrop.color
                if !editing {
                    WorkbenchPreviewDither(colors: previewBackdrop.ditherColors)
                }
            }
        }
        .overlay {
            WorkbenchCornerPixels(color: previewBackdrop == .dark ? .white : palette.accentDeep,
                                  active: previewPressed && !editing)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 0).updating($previewPressed) { _, active, _ in
            active = true
        }, including: editing ? .none : .all)
    }

    private func makeAppearanceCard() {
        let breed = state.catalog?.presets.first(where: { $0.id == state.preset })?.name
        let name = state.appearance["name", default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
        let title = name.isEmpty ? breed ?? "我的小猫" : name
        let coatOptions = appearanceFields["coat"] ?? []
        let coat = (currentCoatCards + coatOptions).first { $0.id == selectedCoat }?.name
        let selectedPigments = coatOptions.first { $0.id == selectedCoat }?.colors ?? []
        let pigments = selectedPigments.isEmpty ? nativeCatPreset?.colors ?? [] : selectedPigments
        let portrait = PetSharePortrait(headwear: state.appearance["accessory"],
                                        eyewear: state.appearance["eyeAccessory"],
                                        eyewearSide: state.appearance["eyeAccessorySide"])
        state.captureAppearance { data in
            guard let data, let sprite = NSImage(data: data),
                  let card = PetAppearanceShareCard.make(sprite: sprite, title: title,
                                                        breed: breed, coat: coat, pigments: pigments, portrait: portrait) else {
                showingCardError = true
                return
            }
            appearanceCard = card
        }
    }

    private func exportPNGButton(id: String) -> some View {
        Button("导出 PNG") { state.exportAppearance() }
            .workbenchButton(palette: palette)
            .disabled(!state.canExportAppearance)
            .help("将当前预览画面导出为透明 PNG")
            .accessibilityLabel("导出 PNG")
            .accessibilityHint("将当前预览画面导出为透明 PNG")
            .accessibilityIdentifier(id)
    }

    private var previewBackdropControls: some View {
        Button {
            showingBackdropChoices.toggle()
        } label: {
            HStack(spacing: 6) {
                backdropIcon(inspectingTransparency ? nil : previewBackdrop)
                Text("背景")
                PixelGlyph(kind: .workbenchChevronDown, color: palette.inkSoft, size: 12)
            }
        }
        .workbenchButton(palette: palette)
        .accessibilityIdentifier("preview-background")
        .accessibilityValue(inspectingTransparency ? "透明度检查" : previewBackdrop.title)
        .popover(isPresented: $showingBackdropChoices, arrowEdge: .bottom) {
            VStack(spacing: 5) {
                ForEach(PreviewBackdrop.allCases) { backdrop in
                    backdropChoice(backdrop.title, id: backdrop.rawValue, backdrop: backdrop,
                                   selected: !inspectingTransparency && previewBackdrop == backdrop) {
                        previewBackdrop = backdrop
                        inspectingTransparency = false
                    }
                }
                backdropChoice("透明度检查", id: "transparency", backdrop: nil, selected: inspectingTransparency) {
                    inspectingTransparency.toggle()
                }
            }
            .frame(width: 150)
            .padding(9)
        }
    }

    private func backdropChoice(_ title: String, id: String, backdrop: PreviewBackdrop?, selected: Bool,
                                change: @escaping () -> Void) -> some View {
        Button {
            change()
            showingBackdropChoices = false
        } label: {
            HStack(spacing: 6) {
                backdropIcon(backdrop)
                Text(title)
                Spacer()
                actionSelectionMark(selected)
            }
        }
        .workbenchButton(palette: palette, selected: selected)
        .accessibilityIdentifier("preview-background-\(id)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func backdropIcon(_ backdrop: PreviewBackdrop?) -> some View {
        WorkbenchSteppedShape(step: 1)
            .fill(palette.inkSoft)
            .overlay {
                Group {
                    if let backdrop {
                        backdrop.color
                    } else {
                        PixelChecker(even: palette.panel, odd: palette.borderSoft, cell: 3)
                    }
                }
                .clipShape(PixelBox(corner: 1))
                .padding(1)
            }
            .frame(width: 12, height: 12)
            .accessibilityHidden(true)
    }

    private var previewActionSettings: some View {
        HStack(spacing: WorkbenchLayout.controlGap) {
            Text("预览动作")
            Spacer(minLength: 8)
            HStack(spacing: WorkbenchLayout.controlGap) {
                previewActionButton("待机", action: "sit")
                if state.appearance["frame"] == "CAT" {
                    typingPreviewMenu
                    listeningPreviewControls
                } else {
                    previewActionButton("打字", action: "typing", id: "typing-mode")
                }
            }
        }
        .disabled(state.pixelEditor != nil || state.editingCustom || state.applying || state.loadingCustom)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings-preview-actions")
    }

    private var listeningPreviewControls: some View {
        HStack(spacing: 0) {
            previewActionButton("听音乐", action: "listening")
            if let colors = appearanceFields["headphoneColor"], !colors.isEmpty {
                Menu {
                    Picker("耳机颜色", selection: appearanceBinding("headphoneColor")) {
                        ForEach(colors, id: \.id) { color in
                            Text(color.name).tag(color.id)
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .frame(width: 21, height: 27)
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .workbenchButton(palette: palette, card: true, quiet: true)
                .accessibilityLabel("耳机颜色")
                .accessibilityValue(colors.first {
                    $0.id == state.appearance["headphoneColor", default: "natural"]
                }?.name ?? "")
                .accessibilityIdentifier("headphone-color-picker")
                .help("设置听音乐动作的耳机颜色")
            }
        }
        .fixedSize()
    }

    private var typingPreviewMenu: some View {
        Menu {
            ForEach(typingActions, id: \.0) { action, title in
                Button { selectPreviewAction(action) } label: {
                    if state.action == action {
                        Label(title, systemImage: "checkmark")
                    } else {
                        Text(title)
                    }
                }
                .accessibilityIdentifier("preview-action-\(action)")
            }
        } label: {
            HStack(spacing: 4) {
                Text(typingActionTitle).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
            }
            .fixedSize()
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .workbenchButton(palette: palette, selected: typingIsSelected, quiet: true)
        .accessibilityIdentifier("preview-action-typing-mode")
        .accessibilityAddTraits(typingIsSelected ? .isSelected : [])
    }

    private func previewActionButton(_ title: String, action: String, id: String? = nil) -> some View {
        let selected = state.action == action
        return Button { selectPreviewAction(action) } label: {
            Text(title).fixedSize()
        }
        .workbenchButton(palette: palette, selected: selected, quiet: true)
        .accessibilityIdentifier("preview-action-\(id ?? action)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private func actionSelectionMark(_ selected: Bool) -> some View {
        if selected {
            PixelGlyph(kind: .check, color: palette.accentDeep, size: 10)
        }
    }

    private enum DetailAnchor {
        case appearance, wardrobe, pixelEditor, coatDistribution
    }

    @ViewBuilder
    private var detailPane: some View {
        if state.catalog != nil {
            let isCat = state.appearance["frame", default: "CAT"] == "CAT"
            let wardrobe = isCat && editorPage == .wardrobe
            let coatLayersAvailable = offersCoatLayers
            VStack(alignment: .leading, spacing: WorkbenchLayout.controlGap) {
                if state.pixelEditor == nil || appearancePage == .custom {
                    Group {
                        if isCat { editorHeader }
                        if wardrobe {
                            wardrobeNavigation
                        } else {
                            appearanceNavigation(isCat: isCat)
                        }
                    }
                    .disabled(state.editingCustom || state.loadingCustom || state.applying || state.exportingAppearance)
                }
                GeometryReader { viewport in
                    let card = AppearanceCardSize(in: viewport.size)
                    ScrollViewReader { scroll in
                        ScrollView(.vertical) {
                            Group {
                                if let editor = state.pixelEditor, appearancePage != .custom {
                                    PixelPanel(palette: palette) {
                                        standalonePixelEditorControls(editor).frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .id(DetailAnchor.pixelEditor)
                                } else if wardrobe {
                                    accessoryPanel(appearanceFields)
                                        .id(DetailAnchor.wardrobe)
                                        .disabled(state.loadingCustom || state.applying || state.choosingBreed)
                                } else {
                                    appearancePanel(card: card, coatLayersAvailable: coatLayersAvailable)
                                        .id(DetailAnchor.appearance)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            .padding(.bottom, WorkbenchLayout.detailBottomInset)
                        }
                        .onChange(of: appearancePage) { _ in
                            scroll.scrollTo(DetailAnchor.appearance, anchor: .top)
                        }
                        .onChange(of: wardrobe) { active in
                            scroll.scrollTo(active ? DetailAnchor.wardrobe : DetailAnchor.appearance, anchor: .top)
                        }
                        .onChange(of: showingCoatDistribution) { expanded in
                            if expanded { scroll.scrollTo(DetailAnchor.coatDistribution, anchor: .top) }
                        }
                        .onChange(of: state.pixelEditor != nil) { editing in
                            if appearancePage != .custom {
                                scroll.scrollTo(editing ? DetailAnchor.pixelEditor : DetailAnchor.appearance, anchor: .top)
                            }
                        }
                    }
                    .sheet(isPresented: $showingBreedPicker) {
                        breedPickerSheet(card: card)
                            .workbenchCompanionStyle(workbenchTheme)
                    }
                }
            }
        } else {
            PixelPanel(palette: palette) {
                VStack(spacing: 10) {
                    ProgressView()
                    Text("正在加载形象…")
                        .font(WorkbenchTypography.body())
                        .foregroundStyle(palette.inkSoft)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var editorHeader: some View {
        HStack(spacing: WorkbenchLayout.controlGap) {
            editorTab("形象", glyph: .workbenchCat, page: .appearance)
                .accessibilityIdentifier("workbench-editor-appearance")
            editorTab("衣柜", glyph: .workbenchWardrobe, page: .wardrobe)
                .accessibilityIdentifier("workbench-editor-wardrobe")
            Spacer(minLength: 8)
            if editorPage == .wardrobe {
                accessoryShopButton
            } else {
                breedPickerButton
            }
        }
        .frame(height: WorkbenchLayout.columnHeaderHeight)
        .disabled(state.choosingBreed)
    }

    private func editorTab(_ title: String, glyph: PixelIconKind, page: EditorPage) -> some View {
        let selected = editorPage == page
        return Button {
            guard !selected else { return }
            afterFinishingPixelEditing {
                customEditorStartFailed = false
                editorPage = page
            }
        } label: {
            entryLabel(title, glyph: glyph, selected: selected)
        }
        .workbenchButton(palette: palette, selected: selected, quiet: true)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func sectionTab(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .workbenchButton(palette: palette, selected: selected, quiet: true)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @State private var editingProfile = false
    @State private var draftYear = Calendar.current.component(.year, from: Date())
    @State private var draftMonth = 1
    @State private var draftDay = 1
    @State private var hasBirthDraft = false

    private var draftDays: Int {
        let calendar = Calendar.current
        guard let date = calendar.date(from: DateComponents(year: draftYear, month: draftMonth, day: 1)),
              let range = calendar.range(of: .day, in: .month, for: date) else { return 31 }
        return range.count
    }

    private var yearOptions: [Int] {
        let current = Calendar.current.component(.year, from: Date())
        let stored = state.birthDate.map { Calendar.current.component(.year, from: $0) } ?? current
        return Array(min(stored, current - 20)...max(current, stored))
    }

    private static let birthdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy/MM/dd"
        return formatter
    }()

    private var ageText: String {
        guard let birth = state.birthDate else { return "未知" }
        let now = Date()
        guard birth <= now else { return "未知" }
        let years = Calendar.current.dateComponents([.year], from: birth, to: now).year ?? 0
        return "\(years) 岁"
    }

    private var birthText: String {
        guard let birth = state.birthDate else { return "未设置" }
        return Self.birthdayFormatter.string(from: birth)
    }

    private var genderText: String {
        switch state.gender {
        case "♂": return "♂ 男孩"
        case "♀": return "♀ 女孩"
        default: return "未选择"
        }
    }

    private func beginProfileEdit() {
        state.nameText = state.appearance["name", default: ""]
        state.nameDirty = false
        let calendar = Calendar.current
        let base = state.birthDate ?? Date()
        draftYear = calendar.component(.year, from: base)
        draftMonth = calendar.component(.month, from: base)
        draftDay = calendar.component(.day, from: base)
        hasBirthDraft = state.birthDate != nil
        editingProfile = true
    }

    private func saveProfile() {
        state.commitName()
        if hasBirthDraft {
            var components = DateComponents()
            components.year = draftYear
            components.month = draftMonth
            components.day = min(draftDay, draftDays)
            state.birthDate = Calendar.current.date(from: components)
        } else {
            state.birthDate = nil
        }
        editingProfile = false
    }

    private var namePanel: some View {
        PixelPanel(palette: palette, padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    profileLabel("档案卡")
                    Spacer(minLength: 8)
                    Button(editingProfile ? "保存" : "编辑") {
                        if editingProfile { saveProfile() } else { beginProfileEdit() }
                    }
                    .workbenchButton(palette: palette, prominent: editingProfile)
                    .accessibilityIdentifier(editingProfile ? "profile-save" : "profile-edit")
                }

                Rectangle()
                    .fill(palette.borderSoft.opacity(0.7))
                    .frame(height: 1)

                if editingProfile {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            profileLabel("姓名")
                            PixelTextField(
                                text: Binding(
                                    get: { state.nameText },
                                    set: { state.nameText = $0; state.nameDirty = true }
                                ),
                                placeholder: "给桌宠起个名字",
                                palette: palette
                            )
                            .accessibilityLabel("桌宠姓名")
                            Text("\(state.nameText.count)/8")
                                .font(WorkbenchTypography.supporting())
                                .foregroundStyle(state.nameText.count > 8 ? palette.red : palette.inkSoft)
                                .fixedSize()
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            profileLabel("性别")
                            PixelSelect(
                                options: [("none", "未选择"), ("♂", "♂ 男孩"), ("♀", "♀ 女孩")],
                                selection: $state.gender,
                                palette: palette
                            )
                            .accessibilityLabel("性别")
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            profileLabel("MBTI")
                            PixelSelect(
                                options: [("none", "未选择")] + WorkbenchState.mbtiTypes.map { ($0, $0) },
                                selection: $state.mbti,
                                palette: palette
                            )
                            .accessibilityLabel("MBTI")
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                profileLabel("出生日期")
                                Spacer(minLength: 0)
                                if !hasBirthDraft {
                                    Text("未设置，选择年月日即设置")
                                        .font(WorkbenchTypography.supporting())
                                        .foregroundStyle(palette.inkSoft)
                                }
                                if hasBirthDraft {
                                    Button("清除") { hasBirthDraft = false }
                                        .workbenchButton(palette: palette)
                                }
                            }
                            HStack(spacing: 8) {
                                birthSelect("年", values: yearOptions, selection: $draftYear)
                                birthSelect("月", values: Array(1...12), selection: $draftMonth)
                                birthSelect("日", values: Array(1...draftDays), selection: $draftDay)
                            }
                            .onChange(of: draftYear) { _ in
                                hasBirthDraft = true
                                draftDay = min(draftDay, draftDays)
                            }
                            .onChange(of: draftMonth) { _ in
                                hasBirthDraft = true
                                draftDay = min(draftDay, draftDays)
                            }
                            .onChange(of: draftDay) { _ in hasBirthDraft = true }
                        }
                    }
                    .onExitCommand {
                        editingProfile = false
                        state.nameText = state.appearance["name", default: ""]
                        state.nameDirty = false
                    }
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            profileLabel("姓名")
                            Text(state.appearance["name", default: ""].isEmpty
                                 ? "未命名" : state.appearance["name", default: ""])
                                .font(WorkbenchTypography.body())
                                .foregroundStyle(state.appearance["name", default: ""].isEmpty ? palette.inkSoft : palette.ink)
                                .lineLimit(1)
                        }
                        HStack(spacing: 8) {
                            profileLabel("性别")
                            Text(genderText)
                                .font(WorkbenchTypography.body())
                                .foregroundStyle(state.gender == "none" ? palette.inkSoft : palette.ink)
                        }
                        HStack(spacing: 8) {
                            profileLabel("MBTI")
                            Text(state.mbti == "none" ? "未选择" : state.mbti)
                                .font(WorkbenchTypography.body())
                                .foregroundStyle(state.mbti == "none" ? palette.inkSoft : palette.ink)
                        }
                        HStack(spacing: 8) {
                            profileLabel("出生日期")
                            Text(birthText)
                                .font(WorkbenchTypography.body())
                                .monospacedDigit()
                                .foregroundStyle(state.birthDate == nil ? palette.inkSoft : palette.ink)
                            Spacer(minLength: 8)
                            Text("年龄 \(ageText)")
                                .font(WorkbenchTypography.supporting())
                                .foregroundStyle(palette.inkSoft)
                                .help("年龄根据出生日期自动计算")
                        }
                    }
                }

                userAddressField
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 8).fill(palette.panelAlt))
            }
        }
    }

    private func birthSelect(_ label: String, values: [Int], selection: Binding<Int>) -> some View {
        PixelSelect(
            options: values.map { (String($0), "\($0) \(label)") },
            selection: Binding(
                get: { String(selection.wrappedValue) },
                set: { if let value = Int($0) { selection.wrappedValue = value } }
            ),
            palette: palette
        )
        .accessibilityLabel("出生\(label)")
    }

    private func profileLabel(_ text: String) -> some View {
        Text(text)
            .font(WorkbenchTypography.body())
            .foregroundStyle(palette.inkSoft)
            .fixedSize()
    }

    @State private var savingAppearance = false
    @State private var customName = ""

    private var customAppearanceContent: some View {
        let count = state.customPresets.count
        return VStack(alignment: .leading, spacing: WorkbenchLayout.controlGap) {
            HStack(spacing: WorkbenchLayout.controlGap) {
                entryLabel(state.pixelEditor?.isFurOnly == true ? "毛色画笔" : "像素编辑器",
                           glyph: .workbenchBrush, selected: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button("存为形象") { savingAppearance.toggle() }
                    .workbenchButton(palette: palette)
                    .accessibilityIdentifier("save-custom-appearance")
                exportPNGButton(id: "export-appearance")
            }
            .padding(.bottom, WorkbenchLayout.tightGap)

            if savingAppearance {
                saveAppearanceForm
            }
            if let editor = state.pixelEditor {
                PixelEditorTools(model: editor, palette: palette)
            } else if customEditorStartFailed {
                Button("重试加载画布", action: startCustomEditor)
                    .workbenchButton(palette: palette)
                    .disabled(!canStartCustomEditor)
            } else {
                ProgressView("正在加载画布…")
                    .controlSize(.small)
            }
            if count > 0 || state.customSelected != nil || state.hasPendingBrush {
                PixelDivider(palette: palette)
                HStack {
                    Text(count > 0 ? "已保存形象 \(count.formatted())" : "当前笔迹")
                        .font(WorkbenchTypography.supporting())
                        .foregroundStyle(palette.inkSoft)
                    Spacer()
                    if state.customSelected != nil || state.hasPendingBrush {
                        Button("取消笔迹叠加") {
                            afterFinishingPixelEditing { state.clearCustom() }
                        }
                        .workbenchButton(palette: palette)
                    }
                }
                LazyVGrid(columns: presetColumns, alignment: .leading, spacing: 8) {
                    ForEach(state.customPresets) { preset in
                        customChip(preset)
                    }
                }
            }
        }
        .disabled(state.applying || state.exportingAppearance || state.choosingBreed)
    }

    private var photoGenerator: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 8) {
                ForEach(state.catPhotos.indices, id: \.self) { slot in
                    VStack(alignment: .leading, spacing: 4) {
                        Button {
                            state.chooseCatPhoto(slot)
                        } label: {
                            VStack(spacing: 4) {
                                if let photo = state.catPhotos[slot] {
                                    Image(nsImage: photo.image)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 65, height: 49)
                                        .accessibilityHidden(true)
                                }
                                Text(slot == 0 ? "首图" : "补图 \(slot)")
                                Text(state.catPhotos[slot] == nil ? (slot == 0 ? "上传" : "添加") : "更换")
                                    .font(WorkbenchTypography.supporting())
                            }
                            .frame(minWidth: 65, minHeight: 55)
                        }
                        .workbenchButton(palette: palette)
                        .accessibilityIdentifier(slot == 0 ? "cat-photo-upload" : "cat-photo-upload-\(slot + 1)")
                        .disabled(state.editingCustom || state.applying || state.pixelEditor != nil
                                  || (slot > 0 && state.catPhotos[slot - 1] == nil))
                        if slot > 0 && state.catPhotos[slot] != nil {
                            Button("移除") {
                                var photos = state.catPhotos
                                photos.remove(at: slot)
                                state.catPhotos = photos + [nil]
                                state.photoStatus = ""
                            }
                            .workbenchButton(palette: palette)
                            .accessibilityLabel("移除补图 \(slot)")
                            .disabled(state.editingCustom || state.applying || state.pixelEditor != nil)
                        }
                    }
                }
            }
            if state.catPhotos[0] != nil {
                Button(state.generatingPhoto ? "正在生成…" : "生成桌宠") { state.generateFromCatPhoto() }
                    .workbenchButton(palette: palette, prominent: true)
                    .accessibilityIdentifier("cat-photo-generate")
                    .disabled(state.editingCustom || state.loadingCustom || state.applying || state.pixelEditor != nil)
            }
            Text(state.photoStatus.isEmpty
                 ? (CatPhotoClient.recognizesLocally ? "照片在本机识别。" : "点击生成后，照片会发送到云端识别。")
                    + "首图建议用正面照，可加两张同猫补图，拍清被挡住的部位。"
                 : state.photoStatus)
                .font(WorkbenchTypography.supporting())
                .foregroundStyle(palette.inkSoft)
                .accessibilityIdentifier("cat-photo-status")
            if state.hasPhotoResult {
                PixelDivider(palette: palette)
                Text("生成结果")
                    .font(WorkbenchTypography.sectionTitle)
                    .foregroundStyle(palette.ink)
                HStack(spacing: 8) {
                    Button("调整毛色") { appearancePage = .coat }
                        .workbenchButton(palette: palette)
                        .accessibilityIdentifier("photo-result-appearance")
                    Button("毛色画笔") { state.changeCustomMode(.brush) { _ in } }
                        .workbenchButton(palette: palette, prominent: true)
                        .accessibilityIdentifier("photo-result-brush")
                    Button("存为形象") { savingAppearance.toggle() }
                        .workbenchButton(palette: palette)
                        .accessibilityIdentifier("photo-result-save")
                }
                if savingAppearance { saveAppearanceForm }
                if let catalog = state.catalog {
                    photoEarControls(catalog.fieldsByFrame["CAT"]?["ear"] ?? [], catalog: catalog)
                }
            }
        }
    }

    private func photoEarControls(_ shapes: [AppearanceOption], catalog: AppearanceCatalog) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            earShapeRow(shapes, identifierPrefix: "photo-ear-shape")
            photoEarMarks(catalog)
        }
    }

    private func photoEarMarks(_ catalog: AppearanceCatalog) -> some View {
        DisclosureGroup("耳斑") {
            HStack(alignment: .top, spacing: 10) {
                photoEarMark("画面左耳斑", side: "left", catalog: catalog)
                photoEarMark("画面右耳斑", side: "right", catalog: catalog)
            }
            .padding(.top, 6)
        }
        .font(WorkbenchTypography.body())
        .foregroundStyle(palette.ink)
    }

    private func earShapeControls(_ options: [AppearanceOption], colors: [AppearanceOption]?, size: AppearanceCardSize) -> some View {
        let scope = earScope ?? (earShapeValue("left") == earShapeValue("right") ? .both : .left)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                ForEach(EarEditScope.allCases, id: \.self) { option in
                    sectionTab(option.title, selected: scope == option) { earScope = option }
                        .accessibilityIdentifier("ear-scope-\(option.rawValue)")
                }
                Spacer(minLength: 0)
                if let colors {
                    Text("内耳色").foregroundStyle(palette.inkSoft)
                    PixelColorSelect(title: "内耳色", options: colors,
                                     defaultSwatch: WBTheme.swatchColors(naturalSwatches["earColor"].map { [$0] }),
                                     palette: palette, selection: appearanceBinding("earColor"), compact: true)
                        .accessibilityIdentifier("ear-color-picker")
                }
            }
            partChoices(nil, key: scope.shapeKey, options: options, size: size,
                        selection: earShapeSelection(scope), thumbnail: .headPart)
        }
    }

    private func earShapeSelection(_ scope: EarEditScope) -> Binding<String> {
        Binding(
            get: {
                if scope != .both { return earShapeValue(scope.rawValue) }
                let left = earShapeValue("left")
                return left == earShapeValue("right") ? left : ""
            },
            set: { value in
                // Keep the active scope when the first edit makes a mixed pair.
                earScope = scope
                guard scope == .both else {
                    appearanceBinding(scope.shapeKey).wrappedValue = value
                    return
                }
                var appearance = state.appearance
                appearance["ear"] = value
                appearance["leftEar"] = value
                appearance["rightEar"] = value
                state.appearance = appearance
                state.refresh()
            }
        )
    }

    private func earShapeValue(_ side: String) -> String {
        state.appearance["\(side)Ear"] ?? state.appearance["ear"] ?? "CE01"
    }

    private func earShapeRow(_ options: [AppearanceOption], identifierPrefix: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            earShape("画面左耳", side: "left", options: options, identifierPrefix: identifierPrefix)
            earShape("画面右耳", side: "right", options: options, identifierPrefix: identifierPrefix)
        }
    }

    private func earShape(_ title: String, side: String, options: [AppearanceOption],
                          identifierPrefix: String) -> some View {
        let key = "\(side)Ear"
        let selection = Binding(
            get: { earShapeValue(side) },
            set: { appearanceBinding(key).wrappedValue = $0 }
        )
        return VStack(alignment: .leading, spacing: 4) {
            profileLabel(title)
            PixelSelect(options: options.map { ($0.id, $0.name) }, selection: selection, palette: palette)
                .accessibilityLabel(title)
                .accessibilityValue(options.first { $0.id == selection.wrappedValue }?.name ?? "")
                .accessibilityIdentifier("\(identifierPrefix)-\(side)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func photoEarMark(_ title: String, side: String, catalog: AppearanceCatalog) -> some View {
        let key = "\(side)Ear"
        let options = catalog.photoEarMarks[side] ?? []
        return VStack(alignment: .leading, spacing: 5) {
            profileLabel(title)
            PixelSelect(options: [("none", "无耳斑")] + options.map { ($0.id, $0.name) },
                        selection: Binding(get: { state.photoEarMarks[side] ?? "none" }, set: { mark in
                            state.photoEarMarks[side] = mark == "none" ? nil : mark
                            if mark != "none" && state.appearance[key] == nil {
                                state.appearance[key] = state.appearance["ear"] ?? "CE01"
                            }
                            state.refresh()
                        }), palette: palette)
                .accessibilityLabel(title)
                .accessibilityIdentifier("photo-ear-mark-\(side)")
            if state.photoEarMarks[side] != nil {
                PixelSelect(options: catalog.photoEarPigments.map { ($0.id, $0.name) },
                            selection: Binding(get: { state.photoEarColors[side] ?? "orange" }, set: {
                                state.photoEarColors[side] = $0
                                state.refresh()
                            }), palette: palette)
                    .accessibilityLabel(title + "颜色")
                    .accessibilityIdentifier("photo-ear-pigment-\(side)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var saveAppearanceForm: some View {
        HStack(spacing: 8) {
            PixelTextField(text: $customName, placeholder: "形象名称", palette: palette)
                .onSubmit(saveCurrentAppearance)
                .accessibilityIdentifier("custom-appearance-name")
            Button("保存", action: saveCurrentAppearance)
                .workbenchButton(palette: palette, prominent: true)
                .disabled(customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func standalonePixelEditorControls(_ editor: PixelEditorModel) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(editor.isFurOnly ? "毛色画笔" : "像素编辑器")
                    .font(WorkbenchTypography.sectionTitle)
                    .foregroundStyle(palette.ink)
                Spacer(minLength: 8)
                Button("完成编辑") { state.changeCustomMode(nil) { _ in } }
                    .workbenchButton(palette: palette, prominent: editor.isFurOnly)
                    .accessibilityIdentifier("finish-pixel-editing")
            }
            PixelEditorTools(model: editor, palette: palette)
            Text(editor.isFurOnly
                 ? "点小地图切换部位。画笔只改可见毛发，恢复原毛色可擦掉笔迹。"
                 : "点小地图切换部位，在左侧逐格点绘。完成编辑后可预览动作。")
                .font(WorkbenchTypography.supporting())
                .foregroundStyle(palette.inkSoft)
        }
    }

    private func startCustomEditor() {
        guard canStartCustomEditor else { return }
        customEditorStartFailed = false
        state.changeCustomMode(.brush) { opened in
            customEditorStartFailed = !opened
        }
    }

    private func afterFinishingPixelEditing(_ action: @escaping () -> Void) {
        guard state.pixelEditor != nil else { action(); return }
        state.changeCustomMode(nil) { staged in
            if staged { action() }
        }
    }

    private func saveCurrentAppearance() {
        state.saveCustomAppearance(customName) { saved in
            if saved {
                savingAppearance = false
                customName = ""
            }
        }
    }

    private func customChip(_ preset: CustomPresetInfo) -> some View {
        let selected = state.customSelected == preset.id
        return HStack(spacing: 4) {
            Button {
                afterFinishingPixelEditing { state.chooseCustom(preset) }
            } label: {
                HStack(spacing: 6) {
                    if let image = NSImage(contentsOf: preset.url) {
                        previewTile(image, side: 22)
                    }
                    WorkbenchCardLabel(title: preset.name).lineLimit(1)
                    Spacer(minLength: 2)
                    if selected {
                        PixelGlyph(kind: .check, color: palette.green, size: 10)
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .workbenchButton(palette: palette, selected: selected, card: true)
            .disabled(state.applying)
            .help("在左侧预览这个自定义形象")
            .accessibilityAddTraits(selected ? .isSelected : [])

            Button {
                state.deleteCustom(preset)
            } label: {
                PixelGlyph(kind: .close, color: palette.inkSoft, size: 8)
                    .frame(width: 20, height: 24)
            }
            .workbenchButton(palette: palette, card: true, quiet: true)
            .disabled(state.applying || state.loadingCustom)
            .accessibilityLabel("删除\(preset.name)")
            .help("删除这个自定义形象")
        }
    }


    @ViewBuilder
    private func appearancePanel(card: AppearanceCardSize, coatLayersAvailable: Bool) -> some View {
        if state.catalog != nil {
            let isCat = state.appearance["frame", default: "CAT"] == "CAT"
            let fields = appearanceFields

            VStack(alignment: .leading, spacing: WorkbenchLayout.controlGap) {
                if isCat && appearancePage == .face { faceNavigation }
                Group {
                    if isCat || appearancePage == .custom {
                        appearanceContent(fields: fields, card: card, coatLayersAvailable: coatLayersAvailable)
                            .disabled(appearancePage != .custom && state.choosingBreed)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            LazyVGrid(columns: fieldColumns, alignment: .leading, spacing: 8) {
                                ForEach(dogFields, id: \.0) { key, title in
                                    if let options = fields[key] {
                                        fieldPicker(title: title, key: key, options: options)
                                    }
                                }
                            }
                            paletteRow(options: fields["palette"] ?? [])
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .disabled(state.editingCustom || state.loadingCustom)
            .onChange(of: state.preset) { _ in
                markingRegion = nil
                earScope = nil
                eyeScope = nil
                resetCoatDistributionControls()
            }
            .onChange(of: state.customSelected) { _ in
                earScope = nil
                resetCoatDistributionControls()
            }
        }
    }

    private func appearanceNavigation(isCat: Bool) -> some View {
        HStack(spacing: 4) {
            if isCat {
                ForEach(AppearancePage.allCases.filter { $0 != .photo && $0 != .custom }, id: \.self) { page in
                    sectionTab(page.rawValue, selected: appearancePage == page) {
                        selectAppearancePage(page)
                    }
                    .accessibilityIdentifier("appearance-\(page)")
                }
            } else {
                sectionTab("形象", selected: appearancePage != .custom) {
                    selectAppearancePage(.coat)
                }
                .accessibilityIdentifier("appearance-legacy")
            }
            Spacer(minLength: 0)
            sectionTab(AppearancePage.custom.rawValue, selected: appearancePage == .custom) {
                selectAppearancePage(.custom)
            }
            .accessibilityIdentifier("appearance-custom")
        }
    }

    private func selectAppearancePage(_ page: AppearancePage) {
        guard appearancePage != page else { return }
        afterFinishingPixelEditing {
            earScope = nil
            eyeScope = nil
            customEditorStartFailed = false
            appearancePage = page
        }
    }

    private var faceNavigation: some View {
        HStack(spacing: 4) {
            ForEach(FacePart.allCases, id: \.self) { part in
                sectionTab(part.rawValue, selected: facePart == part) {
                    if facePart != part {
                        earScope = nil
                        eyeScope = nil
                    }
                    facePart = part
                }
                .accessibilityIdentifier("appearance-\(part)")
            }
            Spacer(minLength: 0)
        }
    }

    private var breedPickerButton: some View {
        let currentBreed = visiblePresets.first { $0.id == state.preset } ?? nativeCatPreset
        return Button {
            showingBreedPicker = true
        } label: {
            HStack(spacing: 6) {
                Text("品种")
                    .foregroundStyle(palette.inkSoft)
                if let currentBreed {
                    Text(currentBreed.name)
                }
                PixelGlyph(kind: .workbenchChevronDown, color: palette.inkSoft, size: 12)
            }
            .fixedSize()
        }
        .workbenchButton(palette: palette, accented: true)
        .disabled(visiblePresets.isEmpty || state.choosingBreed || state.applying)
        .accessibilityLabel("选择品种")
        .accessibilityValue(currentBreed?.name ?? "")
        .accessibilityIdentifier("workbench-breed-picker")
    }

    private func breedPickerSheet(card: AppearanceCardSize) -> some View {
        let order = [
            "preset_cat_black", "preset_cat_CC09", "preset_cat_orange", "preset_cat_british_blue",
            "preset_cat_american_shorthair", "preset_cat_CC11", "preset_cat_siamese", "preset_cat_ragdoll",
            "preset_cat_li_hua", "preset_cat_CC10", "preset_cat_calico", "preset_cat_CC12",
        ]
        let presets = visiblePresets
        let arranged = order.compactMap { id in presets.first { $0.id == id } }
        let breeds = arranged + presets.filter { !order.contains($0.id) }
        let columns = card.columns(4)
        let gridWidth = 4 * card.width + 3 * WorkbenchLayout.columnGap
        let rowHeight = card.rowHeight
        let shownRows = min(3, (breeds.count + columns.count - 1) / columns.count)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("选择品种")
                    .font(WorkbenchTypography.pageTitle)
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("关闭") { showingBreedPicker = false }
                    .workbenchButton(palette: palette)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("breed-picker-close")
            }

            ScrollView {
                LazyVGrid(columns: columns, spacing: WorkbenchLayout.controlGap) {
                    ForEach(breeds, id: \.id) { breed in
                        appearanceCard(breed.name, image: state.thumbnails?.breeds[breed.id],
                                       selected: state.preset == breed.id, size: card,
                                       raisedSelection: false) {
                            showingBreedPicker = false
                            if state.preset != breed.id {
                                afterFinishingPixelEditing { state.choosePreset(breed.id) }
                            }
                        }
                        .accessibilityIdentifier("breed-\(breed.id)")
                    }
                }
                .padding(2)
            }
            .frame(width: gridWidth + 4,
                   height: CGFloat(shownRows) * rowHeight + CGFloat(max(0, shownRows - 1)) * WorkbenchLayout.controlGap + 4)

            Text("选择后在左侧预览。满意后点击「应用到桌面」。")
                .font(WorkbenchTypography.body())
                .foregroundStyle(palette.inkSoft)
        }
        .padding(18)
        .background(palette.panel)
    }

    @ViewBuilder
    private func appearanceContent(
        fields: [String: [AppearanceOption]], card: AppearanceCardSize, coatLayersAvailable: Bool
    ) -> some View {
        switch appearancePage {
        case .face:
            switch facePart {
            case .ears:
                VStack(alignment: .leading, spacing: 11) {
                    if let shapes = fields["ear"] { earShapeControls(shapes, colors: fields["earColor"], size: card) }
                    if state.hasPhotoResult, let catalog = state.catalog {
                        photoEarMarks(catalog)
                    }
                }
            case .eyes:
                VStack(alignment: .leading, spacing: 11) {
                    if let shapes = fields["eye"] {
                        let previewKey = state.appearance["palette"] == "CC01" ? "orangeEye" : nil
                        partChoices("眼型", key: "eye", options: shapes, size: card,
                                    previewKey: previewKey, thumbnail: .headPart)
                    }
                    pupilControls(colors: fields["eyeColor"] ?? [])
                }
            case .nose:
                partColorRow("nose", shapeTitle: "鼻形", colorTitle: "鼻色", fields: fields, size: card)
            case .mouth:
                if let options = fields["mouth"] { partChoices("嘴形", key: "mouth", options: options, size: card) }
            }
        case .coat:
            VStack(alignment: .leading, spacing: WorkbenchLayout.controlGap) {
                HStack(spacing: WorkbenchLayout.controlGap) {
                    profileLabel("花色").accessibilityAddTraits(.isHeader)
                    Spacer(minLength: WorkbenchLayout.controlGap)
                    if let options = fields["coat"] {
                        extraCoatPicker(options: options, palettes: fields["palette"] ?? [], compact: true)
                    }
                }
                .frame(minHeight: WorkbenchLayout.coatSectionHeaderHeight)
                coatCards(size: card)
                if coatLayersAvailable {
                    coatDistributionControls(size: card)
                        .padding(.top, WorkbenchLayout.tightGap)
                }
            }
        case .markings:
            markingsControls(size: card)
        case .tail:
            if let options = fields["tail"] { partChoices("尾形", key: "tail", options: options, size: card) }
        case .custom:
            customAppearanceContent
        case .photo:
            photoGenerator
        }
    }

    private var accessoryShopButton: some View {
        Button {
            showingAccessoryShop = true
        } label: {
            entryLabel("配饰商店", glyph: .shoppingBag, selected: true)
        }
        .workbenchButton(palette: palette, accented: true)
        .help("浏览并获取配饰")
        .accessibilityIdentifier("workbench-accessory-shop")
    }

    private var wardrobeNavigation: some View {
        HStack(spacing: 4) {
            ForEach(AccessoryCategory.allCases, id: \.self) { category in
                sectionTab(category.title, selected: accessoryCategory == category) { accessoryCategory = category }
                    .accessibilityIdentifier("workbench-accessory-category-\(category.rawValue)")
            }
            Spacer(minLength: 0)
        }
    }

    private func accessoryPanel(_ fields: [String: [AppearanceOption]]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            let columns = accessoryCategory == .face
                ? Array(repeating: GridItem(.flexible(), spacing: 8), count: 3) : fieldColumns
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(accessoryCategory.slots, id: \.self) { slot in
                    accessoryPicker(slot, category: accessoryCategory, options: slot.options(in: fields))
                }
            }
            if accessoryCategory == .headwear {
                accessorySidePicker(key: AccessorySlot.headwear.rawValue, title: "头饰位置", part: "耳",
                                    options: AccessorySlot.headwear.options(in: fields))
            } else if accessoryCategory == .face {
                accessorySidePicker(key: AccessorySlot.eyewear.rawValue, title: "眼罩位置", part: "眼",
                                    options: AccessorySlot.eyewear.options(in: fields))
            }
        }
        .task { await state.loadAccessoryThumbnails() }
    }

    private var currentCoatCards: [AppearanceOption] {
        let paletteID = state.appearance["palette", default: "CC01"]
        return state.catalog?.workbenchCoatCards?[paletteID] ?? state.catalog?.coatCards[paletteID] ?? []
    }

    private var ownPaletteCoat: String {
        "breed:\(state.appearance["palette", default: "CC01"])"
    }

    private var selectedCoat: String {
        let coat = state.appearance["coat", default: ""]
        return coat == ownPaletteCoat ? "native" : coat
    }

    private func coatThumbnailKey(excluding field: String) -> CoatThumbnailKey {
        let scope = CoatThumbnailScope(preset: state.preset, frame: state.appearance["frame"],
                                       palette: state.appearance["palette"])
        return CoatThumbnailKey(field: field, scope: scope, appearance: state.appearance.filter { $0.key != field && $0.key != "name" },
                                patches: state.furPatches, overlayRevision: state.coatOverlayRevision,
                                retry: coatThumbnailRetries[field, default: 0])
    }

    private func coatCards(size: AppearanceCardSize) -> some View {
        // A different coat selection still uses the same set of thumbnails.
        let field = "coat"
        let key = coatThumbnailKey(excluding: field)
        let result = coatThumbnails
        let images = result?.retained(for: key)
        return LazyVGrid(columns: size.columns(), spacing: WorkbenchLayout.controlGap) {
            ForEach(currentCoatCards, id: \.id) { coat in
                appearanceCard(coat.name, image: images?[coat.id], selected: selectedCoat == coat.id,
                               size: size) {
                    appearanceBinding(field).wrappedValue = coat.id
                }
                .accessibilityIdentifier("coat-\(coat.id)")
            }
        }
        .overlay(alignment: .topTrailing) {
            if result?.key == key, result?.failed == true { coatThumbnailRetry(field) }
        }
        .task(id: key) {
            guard result?.key != key, !Task.isCancelled, coatThumbnailKey(excluding: field) == key else { return }
            let rendered = await state.renderCoatThumbnails()
            guard !Task.isCancelled, coatThumbnailKey(excluding: field) == key else { return }
            coatThumbnails = CoatThumbnailResult(key: key, value: rendered.isEmpty ? nil : rendered,
                                                 previous: coatThumbnails)
        }
    }

    private var nativePaleInDistribution: NativePaleDistribution? {
        state.catalog?.nativePaleInCoatDistribution?[state.appearance["palette", default: ""]]
    }

    private var offersLocalCoatDistribution: Bool { state.offersLocalCoatDistribution }

    private func legacyCoatPresetName(_ id: String) -> String? {
        if let name = state.catalog?.calicoLegacyCoverageNames?[id] { return name }
        switch id {
        case "small-bib": return "小白胸"
        case "high-socks": return "宽白胸高袜"
        case "light-points": return "浅重点"
        case "wide-points": return "宽重点"
        default: return nil
        }
    }

    private func coatDistributionControls(size: AppearanceCardSize) -> some View {
        let title = offersLocalCoatDistribution ? "底色分布" : "底色"
        let distribution = CoatDistribution(state.appearance)
        let savedPreset = distribution.whole.flatMap(legacyCoatPresetName)
        let selectionSummary: String
        if offersLocalCoatDistribution {
            let inheritedPreset = distribution.face == nil || distribution.body == nil ? savedPreset : nil
            selectionSummary = [inheritedPreset ?? "", distribution.localSummary]
                .filter { !$0.isEmpty }.joined(separator: " · ")
        } else {
            let key = coatThumbnailKey(excluding: CoatLayer.coverage.rawValue)
            let selected = coatLayerThumbnails[.coverage]?.retained(for: key)?
                .first(where: { isCoatLayerSelected(.coverage, card: $0) })
            selectionSummary = savedPreset ?? (selected?.id == "native" ? nil : selected?.name) ?? ""
        }
        let collapsedSummary = showingCoatDistribution ? "" : selectionSummary
        return VStack(alignment: .leading, spacing: WorkbenchLayout.controlGap) {
            HStack(spacing: WorkbenchLayout.controlGap) {
                Button {
                    showingCoatDistribution.toggle()
                } label: {
                    HStack(spacing: WorkbenchLayout.tightGap) {
                        Image(systemName: showingCoatDistribution ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .frame(width: 9)
                            .accessibilityHidden(true)
                        Text(title).fixedSize()
                        if !collapsedSummary.isEmpty {
                            Text(collapsedSummary)
                                .font(WorkbenchTypography.supporting())
                                .foregroundStyle(palette.inkSoft)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .workbenchButton(palette: palette, quiet: true)
                .accessibilityLabel(title)
                .accessibilityValue(showingCoatDistribution ? "已展开"
                                    : (collapsedSummary.isEmpty ? "已折叠" : "已折叠，" + collapsedSummary))
                .accessibilityIdentifier("coat-distribution-disclosure")
                if showingCoatDistribution,
                   let colors = state.catalog?.coatBaseColorsByPalette?[state.appearance["palette", default: ""]] {
                    if offersLocalCoatDistribution {
                        Text("浅毛颜色")
                            .font(WorkbenchTypography.body())
                            .foregroundStyle(palette.inkSoft)
                            .accessibilityHidden(true)
                    }
                    coatBaseColorPicker(colors, paleFur: offersLocalCoatDistribution)
                        .disabled(!distribution.hasPaleFur(native: nativePaleInDistribution))
                }
            }
            .frame(minHeight: WorkbenchLayout.coatSectionHeaderHeight)
            .id(DetailAnchor.coatDistribution)
            if showingCoatDistribution {
                if offersLocalCoatDistribution {
                    coatRegionControls(size: size, distribution: distribution)
                } else {
                    coatLayerCards(.coverage, size: size)
                }
            }
        }
    }

    @ViewBuilder
    private func coatRegionControls(size: AppearanceCardSize, distribution: CoatDistribution) -> some View {
        let bodyOnly = state.coatEditorMode == .body
        HStack(spacing: 5) {
            if bodyOnly {
                profileLabel("身体").accessibilityAddTraits(.isHeader)
            } else {
                ForEach(CoatCoverageScope.allCases, id: \.self) { scope in
                    sectionTab(scope.title, selected: coatCoverageScope == scope) { coatCoverageScope = scope }
                        .accessibilityIdentifier("coat-coverage-scope-\(scope.rawValue)")
                }
            }
            Spacer(minLength: 0)
            if let whole = distribution.whole {
                Button("移除整猫预设") {
                    previousWholeCoverage = whole
                    setWholeCoatCoverage(nil)
                }
                .workbenchButton(palette: palette, quiet: true)
                .help("保留头部和身体已单独选择的分布")
                .accessibilityIdentifier("coat-legacy-coverage-clear")
            } else if let previous = previousWholeCoverage {
                Button("撤销") {
                    previousWholeCoverage = nil
                    setWholeCoatCoverage(previous)
                }
                .workbenchButton(palette: palette, quiet: true)
                .accessibilityLabel("恢复整猫预设")
                .accessibilityIdentifier("coat-distribution-undo")
            }
        }
        coatLayerCards(bodyOnly ? .bodyCoverage : coatCoverageScope.layer, size: size)
    }

    private func setWholeCoatCoverage(_ value: String?) {
        state.appearance[CoatLayer.coverage.rawValue] = value
        state.refresh()
    }

    private func resetCoatDistributionControls() {
        showingCoatDistribution = false
        previousWholeCoverage = nil
        coatCoverageScope = .face
        expandedCoatLayers.subtract([.faceCoverage, .bodyCoverage])
    }

    private func coatLayerCards(_ layer: CoatLayer, size: AppearanceCardSize) -> some View {
        let field = layer.rawValue
        let key = coatThumbnailKey(excluding: field)
        let result = coatLayerThumbnails[layer]
        let cards = result?.retained(for: key)
        let failed = result?.key == key && result?.failed == true
        return Group {
            if let cards {
                let primary = cards.filter { $0.secondary != true }
                let secondary = cards.filter { $0.secondary == true }
                let expanded = expandedCoatLayers.contains(layer)
                let hiddenSelection = expanded ? nil : secondary.first { isCoatLayerSelected(layer, card: $0) }
                VStack(alignment: .leading, spacing: WorkbenchLayout.controlGap) {
                    coatLayerGrid(primary, layer: layer, size: size)
                    if !secondary.isEmpty {
                        Button {
                            if expanded {
                                expandedCoatLayers.remove(layer)
                            } else {
                                expandedCoatLayers.insert(layer)
                            }
                        } label: {
                            HStack(spacing: WorkbenchLayout.tightGap) {
                                Text(expanded ? "收起" : "更多")
                                if let hiddenSelection {
                                    Text("当前：\(hiddenSelection.name)")
                                        .foregroundStyle(palette.inkSoft)
                                }
                            }
                        }
                        .workbenchButton(palette: palette, quiet: true)
                        .accessibilityValue(hiddenSelection.map { "当前：\($0.name)" } ?? (expanded ? "已展开" : "已折叠"))
                        .accessibilityIdentifier("\(field)-more")
                        if expanded {
                            coatLayerGrid(secondary, layer: layer, size: size)
                        }
                    }
                }
            } else if failed {
                coatThumbnailRetry(field)
            } else {
                ProgressView("正在加载预览…")
                    .controlSize(.small)
            }
        }
        .frame(minHeight: size.rowHeight, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if failed && cards != nil { coatThumbnailRetry(field) }
        }
        .task(id: key) {
            guard result?.key != key, !Task.isCancelled, coatThumbnailKey(excluding: field) == key else { return }
            let rendered = await state.renderCoatLayerCards(layer)
            guard !Task.isCancelled, coatThumbnailKey(excluding: field) == key else { return }
            coatLayerThumbnails[layer] = CoatThumbnailResult(key: key, value: rendered.isEmpty ? nil : rendered,
                                                             previous: coatLayerThumbnails[layer])
        }
    }

    private func isCoatLayerSelected(_ layer: CoatLayer, card: CoatLayerCard) -> Bool {
        if layer == .coverage {
            let distribution = CoatDistribution(state.appearance)
            if card.id == "native", state.appearance["palette"] == "CC10" {
                return !distribution.hasPaleFur(native: nativePaleInDistribution)
            }
            return distribution.matches(card)
        }
        let selection = state.appearance[layer.rawValue, default: "native"]
        return selection == card.id || selection == card.selectionAlias
    }

    private func coatLayerTitle(_ layer: CoatLayer, card: CoatLayerCard) -> String {
        guard layer == .faceCoverage || layer == .bodyCoverage,
              card.id == "native", card.name == "沿用整猫分布" else { return card.name }
        guard let whole = CoatDistribution(state.appearance).whole else { return "品种原分布" }
        return legacyCoatPresetName(whole).map { "沿用" + $0 } ?? card.name
    }

    private func coatLayerGrid(_ cards: [CoatLayerCard], layer: CoatLayer, size: AppearanceCardSize) -> some View {
        let thumbnail: AppearanceThumbnail = switch layer {
        case .faceCoverage: .coatHead
        case .bodyCoverage: .coatBody
        case .coverage, .detail: .standard
        }
        return LazyVGrid(columns: size.columns(), spacing: WorkbenchLayout.controlGap) {
            ForEach(cards) { card in
                let selected = isCoatLayerSelected(layer, card: card)
                appearanceCard(coatLayerTitle(layer, card: card), image: NSImage(data: card.png), selected: selected,
                               size: size, thumbnail: thumbnail) {
                    guard !selected else { return }
                    selectCoatLayer(layer, card: card)
                }
                .accessibilityIdentifier("\(layer.rawValue)-\(card.id)")
            }
        }
    }

    private func coatThumbnailRetry(_ field: String) -> some View {
        Button("重新加载预览") { coatThumbnailRetries[field, default: 0] += 1 }
            .workbenchButton(palette: palette)
            .accessibilityIdentifier("\(field)-thumbnail-retry")
    }

    private func selectCoatLayer(_ layer: CoatLayer, card: CoatLayerCard) {
        if layer == .coverage {
            let current = CoatDistribution(state.appearance)
            guard !current.matches(card) else { return }
            applyCoatDistribution(CoatDistribution(preset: card, currentFace: current.face))
            return
        }
        state.appearance[layer.rawValue] = card.id == "native" ? nil : card.id
        state.refresh()
    }

    private func applyCoatDistribution(_ distribution: CoatDistribution) {
        var appearance = state.appearance
        distribution.write(to: &appearance)
        state.appearance = appearance
        state.refresh()
    }

    private func markingsControls(size: AppearanceCardSize) -> some View {
        let breed = state.appearance["palette", default: "CC01"]
        let regions = state.catalog?.markingRegionsByPalette[breed] ?? MarkingRegion.allCases
        let current = markingRegion.flatMap { regions.contains($0) ? $0 : nil } ?? regions[0]
        let key = coatThumbnailKey(excluding: current.rawValue)
        let result = markingThumbnails[current]
        let deck = result?.retained(for: key)
        let failed = result?.key == key && result?.failed == true
        return VStack(alignment: .leading, spacing: WorkbenchLayout.controlGap) {
            HStack(spacing: WorkbenchLayout.tightGap) {
                ForEach(regions, id: \.self) { region in
                    sectionTab(region.title, selected: current == region) { markingRegion = region }
                        .accessibilityIdentifier("marking-region-\(region.rawValue)")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("花纹部位")

            VStack(alignment: .leading, spacing: WorkbenchLayout.tightGap) {
                if let deck {
                    let selected = state.appearance[deck.field] ?? "native"
                    let thumbnail: AppearanceThumbnail = current == .forehead || current == .tail ? .markingDetail : .markingWide
                    LazyVGrid(columns: size.columns(), spacing: WorkbenchLayout.controlGap) {
                        ForEach(deck.cards) { card in
                            appearanceCard(card.name, image: NSImage(data: card.png),
                                           selected: card.id == selected || card.id == "current", size: size, thumbnail: thumbnail) {
                                guard card.id != selected && card.id != "current" else { return }
                                state.appearance[deck.field] = card.id == "native" ? nil : card.id
                                state.refresh()
                            }
                            .accessibilityIdentifier("marking-\(current.rawValue)-\(card.id)")
                            .disabled(card.id == "current" || result?.key != key || failed)
                        }
                    }
                    if !deck.cards.contains(where: { $0.id == selected || $0.id == "current" }) {
                        markingNote("当前花纹在这个搭配里不可见。")
                    } else if let note = deck.note {
                        markingNote(note)
                    }
                }
                if failed {
                    coatThumbnailRetry(current.rawValue)
                } else if deck == nil {
                    ProgressView("正在加载预览…").controlSize(.small)
                }
            }
            .frame(minHeight: size.rowHeight, alignment: .topLeading)
        }
        .task(id: key) {
            guard result?.key != key, !Task.isCancelled, coatThumbnailKey(excluding: current.rawValue) == key else { return }
            let rendered = await state.renderMarkingCards(current)
            guard !Task.isCancelled, coatThumbnailKey(excluding: current.rawValue) == key else { return }
            markingThumbnails[current] = CoatThumbnailResult(key: key, value: rendered, previous: markingThumbnails[current])
        }
    }

    private func markingNote(_ note: String) -> some View {
        Text(note)
            .font(WorkbenchTypography.supporting())
            .foregroundStyle(palette.inkSoft)
    }

    private func appearanceCard(
        _ title: String, image: NSImage?, selected: Bool, size: AppearanceCardSize,
        thumbnail: AppearanceThumbnail = .standard, raisedSelection: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        let side = size.spriteSide * thumbnail.scale
        return Button(action: action) {
            VStack(spacing: WorkbenchLayout.appearanceCardSpacing) {
                ZStack {
                    if let image {
                        previewTile(image, side: side)
                            .offset(x: (0.5 - thumbnail.center.x) * side, y: (0.5 - thumbnail.center.y) * side)
                    }
                }
                .frame(width: max(0, size.width - 2 * WorkbenchLayout.appearanceCardPadding), height: size.imageHeight)
                .clipped()
                .accessibilityHidden(true)
                WorkbenchCardLabel(title: title)
                    .foregroundStyle(palette.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(height: size.labelHeight)
                    .offset(y: -1)
            }
            .padding(WorkbenchLayout.appearanceCardPadding)
            .frame(width: size.width, height: size.rowHeight)
            .overlay(alignment: .topTrailing) {
                if selected {
                    AppearanceCardCheckmark(
                        accent: workbenchTheme == .sand ? Color(pixelHex: 0xEFB373) : palette.accent,
                        ink: workbenchTheme == .sand ? palette.ink : .white,
                        hidesWhenDisabled: raisedSelection
                    )
                }
            }
        }
        .workbenchButton(palette: palette, selected: selected, card: true, raisedSelection: raisedSelection)
        .zIndex(raisedSelection && selected ? 1 : 0)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func previewTile(_ image: NSImage, side: CGFloat) -> some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.none)
            .scaledToFit()
            .frame(width: side, height: side)
    }

    private func partChoices(
        _ title: String?, key: String, options: [AppearanceOption], size: AppearanceCardSize,
        selection: Binding<String>? = nil, previewKey: String? = nil, thumbnail: AppearanceThumbnail = .standard
    ) -> some View {
        let choice = selection ?? appearanceBinding(key)
        return VStack(alignment: .leading, spacing: 6) {
            if let title { profileLabel(title) }
            LazyVGrid(columns: size.columns(), spacing: WorkbenchLayout.controlGap) {
                ForEach(options, id: \.id) { option in
                    appearanceCard(option.name, image: state.thumbnails?.parts[previewKey ?? key]?[option.id],
                                   selected: choice.wrappedValue == option.id, size: size, thumbnail: thumbnail) {
                        choice.wrappedValue = option.id
                    }
                    .accessibilityIdentifier("\(key)-shape-\(option.id)")
                }
            }
        }
    }

    private let patchRegions = [
        ("head", "头脸"), ("torso", "胸口／后身"),
        ("leftForeleg", "画面左前肢"), ("rightForeleg", "画面右前肢"),
        ("leftPaw", "画面左前爪"), ("rightPaw", "画面右前爪"),
    ]

    private func furPatchEditor(_ catalog: AppearanceCatalog) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Menu("按部位添加斑块") {
                ForEach(patchRegions, id: \.0) { part, label in
                    Menu(label) {
                        ForEach(catalog.furPatchPresets.filter { $0.part == part }) { preset in
                            Button(preset.name) { state.addFurPatch(preset) }
                        }
                    }
                }
            }
            .fixedSize()
            .disabled(state.furPatches.count >= catalog.furPatchLimit)
            .accessibilityIdentifier("fur-patch-add")
            if !state.furPatches.isEmpty {
                Menu {
                    ForEach(Array(state.furPatches.enumerated()), id: \.element.id) { index, patch in
                        Button("\(index + 1) · \(state.furPatchPreset(patch.preset)?.name ?? "斑块")") {
                            state.selectFurPatch(patch.id)
                        }
                    }
                } label: {
                    if let patch = state.selectedFurPatch, let preset = state.furPatchPreset(patch.preset) {
                        let index = state.furPatches.firstIndex { $0.id == patch.id } ?? 0
                        Label("\(index + 1) · \(preset.name)", systemImage: "square.on.square")
                    } else {
                        Text("选择斑块（\(state.furPatches.count)）")
                    }
                }
                .accessibilityIdentifier("fur-patch-selection")
            }
            if let patch = state.selectedFurPatch, let preset = state.furPatchPreset(patch.preset) {
                furPatchControls(patch, preset: preset, catalog: catalog)
            }
        }
    }

    private func furPatchControls(_ patch: FurPatch, preset: FurPatchPreset, catalog: AppearanceCatalog) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Menu {
                    ForEach(preset.shapes) { shape in
                        Button(shape.name) { editFurPatch(patch) { $0.shape = shape.id } }
                    }
                } label: {
                    Text(preset.shapes.first { $0.id == patch.shape }?.name ?? "形状")
                }
                .accessibilityLabel("斑块形状")
                .accessibilityIdentifier("fur-patch-shape")
                ColorPicker("颜色", selection: Binding(
                    get: { WBTheme.swatchColors([patch.color]).first ?? .white },
                    set: { color in
                        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
                        let channels = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent].map { Int(($0 * 255).rounded()) }
                        let code = String(format: "#%02X%02X%02X", channels[0], channels[1], channels[2])
                        editFurPatch(patch) { $0.color = code }
                    }), supportsOpacity: false)
                    .fixedSize()
            }
            HStack(spacing: 8) {
                Stepper("宽 \(patch.width)", value: Binding(
                    get: { patch.width }, set: { width in editFurPatch(patch) { $0.width = width } }),
                        in: catalog.furPatchDimensions.range)
                Stepper("高 \(patch.height)", value: Binding(
                    get: { patch.height }, set: { height in editFurPatch(patch) { $0.height = height } }),
                        in: catalog.furPatchDimensions.range)
            }
            .font(WorkbenchTypography.supporting())
            HStack(spacing: 7) {
                Button("翻转") { editFurPatch(patch) { $0.flipped.toggle() } }
                Button("镜像复制") { state.mirrorFurPatch(patch) }
                    .disabled(state.furPatches.count >= catalog.furPatchLimit)
                Button("删除") { state.removeFurPatch(patch.id) }
                Spacer(minLength: 0)
                Button("收起选框") { state.selectFurPatch(nil) }
            }
            .workbenchButton(palette: palette, selected: false)
            Text(state.action == "sit" ? "拖选框移动，拖方块调宽高。" : "切回待机可继续在预览上拖动。")
                .font(WorkbenchTypography.supporting())
                .foregroundStyle(palette.inkSoft)
        }
    }

    private func editFurPatch(_ patch: FurPatch, change: (inout FurPatch) -> Void) {
        var updated = patch
        change(&updated)
        state.adjustFurPatch(updated)
    }

    private var nameCountColor: Color {
        let count = state.appearance["name", default: ""].count
        return (count == 0 || count > 8) ? palette.red : palette.inkSoft
    }

    @ViewBuilder
    private func partColorRow(
        _ part: String, shapeTitle: String, colorTitle: String, fields: [String: [AppearanceOption]], size: AppearanceCardSize
    ) -> some View {
        let colorKey = part + "Color"
        if let shapes = fields[part], let colors = fields[colorKey] {
            VStack(alignment: .leading, spacing: 11) {
                partChoices(shapeTitle, key: part, options: shapes, size: size)
                fieldPicker(title: colorTitle, key: colorKey, options: colors,
                            defaultSwatch: WBTheme.swatchColors(naturalSwatches[colorKey].map { [$0] }))
            }
        }
    }


    @ViewBuilder
    private func accessoryPicker(
        _ slot: AccessorySlot, category: AccessoryCategory, options: [AppearanceOption]
    ) -> some View {
        let key = slot.rawValue
        let title = slot.title(in: category)
        let choices = options.filter { $0.id == "A00" || state.ownsAccessory($0.id) }
        let selection = Binding(
            get: {
                let worn = state.appearance[key, default: "A00"]
                return choices.contains { $0.id == worn } ? worn : "A00"
            },
            set: { value in
                let worn = state.appearance[key, default: "A00"]
                guard value != worn, value != "A00" || options.contains(where: { $0.id == worn }) else { return }
                var appearance = state.appearance
                appearance[key] = value
                appearance.removeValue(forKey: "\(key)Side")
                if key == "clothing" {
                    if value == AccessoryShopItem.vanGoghOutfit {
                        appearance["accessory"] = AccessoryShopItem.vanGoghHat
                        appearance.removeValue(forKey: "accessorySide")
                    } else if worn == AccessoryShopItem.vanGoghOutfit,
                              appearance["accessory"] == AccessoryShopItem.vanGoghHat {
                        appearance["accessory"] = "A00"
                    }
                }
                state.appearance = appearance
                state.refresh()
            }
        )
        let id = selection.wrappedValue
        if options.contains(where: { $0.id != "A00" }) {
            let name = choices.first { $0.id == id && id != "A00" }?.name ?? "未佩戴"
            Menu {
                Picker(title, selection: selection) {
                    ForEach(choices, id: \.id) { choice in
                        Text(choice.id == "A00" ? "不佩戴" : choice.name).tag(choice.id)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                accessoryPickerLabel(slot, category: category, title: title, detail: name, id: id, hasMenu: true)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .workbenchButton(palette: palette, selected: id != "A00", card: true)
            .accessibilityLabel(title)
            .accessibilityValue(name)
            .accessibilityIdentifier("\(key)-picker")
        } else {
            accessoryPickerLabel(slot, category: category, title: title, detail: "暂无素材", id: "A00", hasMenu: false)
                .background(RoundedRectangle(cornerRadius: 9).fill(palette.panelAlt))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("\(key)-empty")
        }
    }

    private func accessoryPickerLabel(_ slot: AccessorySlot, category: AccessoryCategory, title: String,
                                      detail: String, id: String, hasMenu: Bool) -> some View {
        let thumbnail = state.accessoryThumbnails[AccessoryShopItem.ownershipID(id)]
        let iconSize: CGFloat = category == .face ? 26 : 32
        return HStack(spacing: 7) {
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(category.sampleBackground)
                if let thumbnail {
                    previewTile(thumbnail, side: iconSize)
                } else {
                    PixelGlyph(kind: slot.placeholderGlyph, color: palette.inkSoft, size: 16)
                }
            }
            .frame(width: iconSize, height: iconSize)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                WorkbenchCardLabel(title: title)
                    .foregroundStyle(palette.ink)
                Text(detail)
                    .font(WorkbenchTypography.body())
                    .foregroundStyle(id == "A00" ? palette.inkSoft : palette.accentDeep)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if hasMenu {
                PixelGlyph(kind: .workbenchChevronDown, color: palette.inkSoft, size: 12)
            }
        }
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, minHeight: 54)
    }

    @ViewBuilder
    private func accessorySidePicker(key: String, title: String, part: String, options: [AppearanceOption]) -> some View {
        let worn = state.appearance[key, default: "A00"]
        if let original = options.first(where: { $0.id == worn })?.accessorySide, state.ownsAccessory(worn) {
            let sideKey = "\(key)Side"
            let selection = Binding(
                get: { state.appearance[sideKey, default: original] },
                set: { side in
                    state.appearance[sideKey] = side == original ? nil : side
                    state.refresh()
                }
            )
            VStack(alignment: .leading, spacing: 4) {
                Text(title).foregroundStyle(palette.inkSoft)
                Picker(title, selection: selection) {
                    Text("画面左\(part)").tag("left")
                    Text("画面右\(part)").tag("right")
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("\(sideKey)-picker")
            }
        }
    }

    private func fieldPicker(
        title: String, key: String, options: [AppearanceOption], defaultSwatch: [Color]? = nil,
        selection: Binding<String>? = nil
    ) -> some View {
        let binding = selection ?? appearanceBinding(key)
        let accessibilityID = switch key {
        case "eyeColor": "eye-color-picker"
        case "earColor": "ear-color-picker"
        case "noseColor": "nose-color-picker"
        default: "\(key)-picker"
        }
        return VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(WorkbenchTypography.body())
                .foregroundStyle(palette.inkSoft)
            Group {
                if let defaultSwatch {
                    PixelColorSelect(title: title, options: options, defaultSwatch: defaultSwatch,
                                     palette: palette, selection: binding)
                } else {
                    PixelSelect(options: options.map { (id: $0.id, name: $0.name) },
                                selection: binding, palette: palette)
                        .accessibilityLabel(title)
                }
            }
            .accessibilityIdentifier(accessibilityID)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func pupilColor(_ side: EyeEditScope) -> String {
        state.appearance[side.rawValue + "EyeColor"] ?? state.appearance["eyeColor"] ?? "natural"
    }

    private func pupilControls(colors: [AppearanceOption]) -> some View {
        let hasDifferentColors = pupilColor(.left) != pupilColor(.right)
        let scope = eyeScope ?? (hasDifferentColors ? .left : .both)
        let sides: [EyeEditScope] = scope == .both ? [.left, .right] : [scope]
        // Use the color swatch for the saved pupil even when it uses a retired style.
        let hasInnerPupil = sides.allSatisfy {
            (state.appearance[$0.rawValue + "InnerPupil"] ?? state.appearance["innerPupil"] ?? "round") == "round"
        }
        let naturalKey = hasInnerPupil ? "eyeColor" : "singleEyeColor"
        let swatch = WBTheme.swatchColors(naturalSwatches[naturalKey].map { [$0] })
        let selection = Binding(
            get: {
                let color = pupilColor(sides[0])
                return sides.allSatisfy { pupilColor($0) == color } ? color : ""
            },
            set: { color in
                var appearance = state.appearance
                for side in sides { appearance[side.rawValue + "EyeColor"] = color }
                state.appearance = appearance
                state.refresh()
            }
        )
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 5) {
                if scope != .both || hasDifferentColors {
                    ForEach(EyeEditScope.allCases, id: \.self) { option in
                        sectionTab(option.title, selected: scope == option) { eyeScope = option }
                            .accessibilityIdentifier("\(option.rawValue)-eye-pupil-picker")
                    }
                } else {
                    Button("左右分别编辑") { eyeScope = .left }
                        .workbenchButton(palette: palette)
                        .accessibilityIdentifier("split-eye-colors")
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Text("瞳色")
                    .font(WorkbenchTypography.body())
                    .foregroundStyle(palette.inkSoft)
                PixelColorSelect(title: "瞳色", options: colors, defaultSwatch: swatch, palette: palette,
                                 selection: selection, mixedName: "左右不同")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("\(scope.rawValue)-eye-color-outer")
            }
            .id(scope)
        }
    }

    private var nativeCatPreset: AppearancePreset? {
        let paletteID = state.appearance["palette", default: "CC01"]
        return state.catalog?.presets.first { $0.frame == "CAT" && $0.palette == paletteID }
    }

    private var naturalSwatches: [String: String] { nativeCatPreset?.naturalSwatches ?? [:] }

    private func coatBaseColorPicker(_ options: [AppearanceOption], paleFur: Bool) -> some View {
        let field = CoatLayer.baseColorField
        let colors = paleFur ? options.map { option in
            option.id == "native" ? AppearanceOption(id: option.id, name: "原浅毛色", colors: option.colors) : option
        } : options
        return PixelColorSelect(
            title: paleFur ? "浅毛颜色" : "底色颜色", options: colors, defaultSwatch: [], palette: palette,
            selection: Binding(get: { state.appearance[field, default: "native"] }, set: { color in
                state.appearance[field] = color == "native" ? nil : color
                state.refresh()
            }),
            compact: true
        )
        .accessibilityIdentifier("coat-base-color-picker")
    }

    private func extraCoatPicker(
        options: [AppearanceOption], palettes: [AppearanceOption], compact: Bool = false
    ) -> some View {
        let curatedIDs = Set(state.catalog?.coatCards.values.flatMap { $0.dropFirst().map(\.id) } ?? [])
        let displayedIDs = Set(currentCoatCards.map(\.id))
        let nativeColors = palettes.first { $0.id == state.appearance["palette"] }?.colors
        let extras = options.filter { $0.id != ownPaletteCoat && !displayedIDs.contains($0.id) && !curatedIDs.contains($0.id) }.map { option in
            option.id == "native" ? AppearanceOption(id: option.id, name: "底稿色", colors: nativeColors) : option
        }
        let ordered = extras.filter { !$0.id.hasPrefix("breed:") } + extras.filter { $0.id.hasPrefix("breed:") }
        let title = compact ? "其他花色" : "其他毛色"
        return HStack(spacing: WorkbenchLayout.controlGap) {
            if !compact { profileLabel(title) }
            PixelColorSelect(title: title, options: ordered, defaultSwatch: [], palette: palette,
                             selection: Binding(get: { selectedCoat }, set: { appearanceBinding("coat").wrappedValue = $0 }),
                             mixedName: compact ? title : "选择" + title, compact: compact)
                .accessibilityIdentifier("coat-picker")
                .frame(maxWidth: compact ? nil : .infinity, alignment: .leading)
        }
    }

    private func paletteRow(options: [AppearanceOption]) -> some View {
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("毛色")
                    .font(WorkbenchTypography.body())
                    .foregroundStyle(palette.inkSoft)
                if let selected = options.first(where: { $0.id == state.appearance["palette"] }) {
                    Text(selected.name)
                        .font(WorkbenchTypography.body())
                        .foregroundStyle(palette.inkSoft.opacity(0.8))
                }
            }
            HStack(spacing: 6) {
                ForEach(options, id: \.id) { option in
                    let selected = state.appearance["palette"] == option.id
                    Button {
                        state.appearance["palette"] = option.id
                        state.refresh()
                    } label: {
                        WorkbenchColorChip(palette: palette, side: 22, selected: selected) {
                            PixelSwatch(colors: WBTheme.paletteColors(option.id, catalogColors: option.colors),
                                        size: 22)
                        }
                        .frame(width: 27, height: 27)
                    }
                    .workbenchButton(palette: palette, selected: selected, card: true, quiet: true)
                    .accessibilityLabel(option.name)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("palette-\(option.id)")
                    .help(option.name)
                }
                Spacer(minLength: 0)
            }
        }
    }


    private var footer: some View {
        VStack(spacing: 6) {
            HStack(spacing: WorkbenchLayout.controlGap) {
                Button {
                    showingDesktopSettings = true
                } label: {
                    entryLabel("设置", glyph: .workbenchSettings, iconSize: 16)
                        .frame(minHeight: 22)
                }
                .workbenchButton(palette: palette)
                .accessibilityIdentifier("workbench-desktop-settings")
                headerActions.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 8)
                if let editor = state.pixelEditor {
                    WorkbenchBrushStatus(editor: editor) { applyStatus(brushChanged: $0) }
                } else {
                    applyStatus(brushChanged: false)
                }
                applyButton
            }
        }
        .padding(.vertical, 6)
        .background {
            palette.backgroundAlt.padding(.horizontal, -WorkbenchLayout.outerInset)
                .padding(.bottom, -WorkbenchLayout.panelGap)
        }
    }

    private var desktopSettingsPage: some View {
        VStack(alignment: .leading, spacing: WorkbenchLayout.panelGap) {
            HStack(spacing: WorkbenchLayout.controlGap) {
                Button {
                    showingTypingSummary = false
                    state.showsMeetingRecordings = false
                    showingDesktopSettings = false
                } label: {
                    PixelGlyph(kind: .arrowLeft, color: palette.inkSoft, size: 14)
                        .frame(height: 20)
                }
                .workbenchButton(palette: palette)
                .help("返回")
                .accessibilityLabel("返回")
                .accessibilityIdentifier("workbench-return-appearance")
                Text("设置").font(PixelFont.font(16)).accessibilityAddTraits(.isHeader)
                headerDragArea()
            }

            ScrollView {
                VStack(spacing: WorkbenchLayout.panelGap) {
                    settingsGroup("工作台与预览") {
                        workbenchThemeSetting
                        previewActionSettings
                    }
                    settingsGroup("形象") {
                        desktopPetSettings
                    }
                    settingsGroup("打字") {
                        typingSettings
                    }
                    settingsGroup("翻译") {
                        translationSettings
                    }
                    settingsGroup("帮助与版本") {
                        HStack {
                            helpMenu
                            Spacer()
                            if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                                Text("陪你喵  v\(version)")
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.inkSoft)
                            }
                        }
                    }
                }
                .padding(.bottom, WorkbenchLayout.tightGap)
            }
            .accessibilityIdentifier("workbench-settings-scroll")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(palette.ink)
        .toggleStyle(.checkbox)
        .tint(palette.accent)
    }

    private func settingsGroup<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        PixelPanel(palette: palette, padding: 12) {
            VStack(alignment: .leading, spacing: WorkbenchLayout.controlGap) {
                Text(title)
                    .font(WorkbenchTypography.sectionTitle)
                    .accessibilityAddTraits(.isHeader)
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var desktopPetSettings: some View {
        VStack(alignment: .leading, spacing: WorkbenchLayout.controlGap) {
            HStack(spacing: WorkbenchLayout.controlGap) {
                Toggle("显示桌宠", isOn: Binding(get: { state.petIsVisible }, set: state.setVisibility))
                Spacer()
                Button("归位", action: state.reset)
                    .workbenchButton(palette: palette)
                    .help("将桌宠移回屏幕")
            }
            HStack(spacing: WorkbenchLayout.controlGap) {
                Text("桌宠大小")
                Spacer(minLength: 8)
                Slider(value: $state.petSize, in: DesktopPetSize.range)
                    .tint(palette.accentDeep)
                    .frame(maxWidth: 260)
                    .accessibilityLabel("桌宠大小")
                Text("\(Int(state.petSize)) px")
                    .monospacedDigit()
                    .foregroundStyle(palette.inkSoft)
                    .frame(minWidth: 48, alignment: .trailing)
            }
            Toggle("眼神跟随", isOn: $state.eyeFollow)
                .accessibilityIdentifier("eye-follow-toggle")
                .help("让猫咪眼睛的小高光跟随鼠标方向")
                .onChange(of: state.eyeFollow) { state.setEyeFollow($0) }
        }
    }

    private var typingSettings: some View {
        VStack(alignment: .leading, spacing: WorkbenchLayout.controlGap) {
            Toggle("打字动画", isOn: Binding(get: { state.typingAnimationEnabled }, set: state.setTypingAnimation))
                .help("按键时让桌面上的小猫打字，需要输入监控")
                .accessibilityIdentifier("typing-animation-toggle")
            Toggle("本地打字统计", isOn: Binding(get: { state.typingStatsEnabled }, set: state.setTypingStats))
                .help("在本机记录活跃打字时长和按键次数，需要输入监控")
                .accessibilityIdentifier("typing-stats-toggle")
            DisclosureGroup(isExpanded: $showingTypingSummary) {
                TypingActivitySummary(activity: typingActivity, palette: palette)
                    .padding(.top, WorkbenchLayout.tightGap)
            } label: {
                Text("今日打字统计")
            }
            .accessibilityIdentifier("typing-stats-disclosure")
            .onChange(of: showingTypingSummary) { expanded in
                if expanded { typingActivity.refreshToday() }
            }
            HStack(spacing: WorkbenchLayout.controlGap) {
                Text(state.typingStatus.text)
                    .font(WorkbenchTypography.supporting())
                    .foregroundStyle(palette.inkSoft)
                Spacer(minLength: 8)
                if state.typingStatus == .needsPermission {
                    Button("输入监控设置", action: state.openInputSettings)
                        .workbenchButton(palette: palette)
                }
            }
        }
    }

    private var translationSettings: some View {
        HStack(spacing: WorkbenchLayout.controlGap) {
            Toggle("划词翻译", isOn: Binding(get: { state.selectionTranslationEnabled }, set: state.setSelectionTranslation))
                .disabled(!TranslationEngine.isAvailable)
                .help(TranslationEngine.isAvailable ? "选中英文后显示翻译按钮，需要辅助功能权限" : "需要 macOS 15 或更新版本")
                .accessibilityIdentifier("selection-translation-toggle")
            Spacer(minLength: 8)
            if state.translationNeedsPermission {
                Button("辅助功能设置", action: state.openAccessibilitySettings)
                    .workbenchButton(palette: palette)
            }
        }
    }

    private var workbenchThemeSetting: some View {
        HStack(spacing: WorkbenchLayout.controlGap) {
            Text("工作台配色")
                .accessibilityHidden(true)
            Spacer(minLength: 6)
            Menu {
                Picker("工作台配色", selection: $workbenchTheme) {
                    ForEach(WorkbenchTheme.allCases) { theme in
                        Text(theme.title)
                            .tag(theme)
                            .accessibilityIdentifier("workbench-theme-\(theme.rawValue)")
                    }
                }
                .pickerStyle(.inline)
            } label: {
                HStack(spacing: 6) {
                    themeSwatch(workbenchTheme)
                    Text(workbenchTheme.title)
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
                }
                .fixedSize()
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .workbenchButton(palette: palette)
            .accessibilityLabel("工作台配色")
            .accessibilityValue(workbenchTheme.title)
            .accessibilityIdentifier("workbench-theme")
        }
    }

    private func themeSwatch(_ theme: WorkbenchTheme) -> some View {
        let colors = theme.appearancePalette
        let shape = RoundedRectangle(cornerRadius: 2)
        return shape.fill(colors.accent.opacity(0.65))
            .frame(width: 11, height: 11)
            .accessibilityHidden(true)
    }

    private var userAddressField: some View {
        let address = isEditingUserAddress ? PetUserAddress.normalized(userAddressDraft) : savedUserAddress
        return VStack(alignment: .leading, spacing: 5) {
            Text("小猫怎么称呼你")
                .foregroundStyle(palette.ink)
            HStack(spacing: 8) {
                if isEditingUserAddress {
                    UserAddressInput(text: $userAddressDraft, palette: palette, onSubmit: commitUserAddress)
                    Button("保存", action: commitUserAddress)
                        .workbenchButton(palette: palette)
                        .accessibilityIdentifier("pet-user-address-save")
                } else {
                    Text(verbatim: address.isEmpty ? "未设置" : address)
                        .foregroundStyle(address.isEmpty ? palette.inkSoft : palette.ink)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("pet-user-address-value")
                    Button("编辑", action: beginUserAddressEdit)
                        .workbenchButton(palette: palette)
                        .accessibilityIdentifier("pet-user-address-edit")
                }
            }
            Text(verbatim: "专注完成时 · " + PetUserAddress.focusFinishedMessage(address: address))
                .font(WorkbenchTypography.supporting())
                .foregroundStyle(palette.inkSoft)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("pet-user-address-example")
        }
    }

    private struct UserAddressInput: View {
        @Binding var text: String
        let palette: PixelPalette
        let onSubmit: () -> Void
        @FocusState private var focused: Bool

        var body: some View {
            PixelTextField(text: $text, placeholder: "例如：阿澄", palette: palette, focus: $focused)
                .accessibilityLabel("小猫怎么称呼你")
                .accessibilityIdentifier("pet-user-address")
                .onSubmit(onSubmit)
                .onAppear {
                    DispatchQueue.main.async { focused = true }
                }
        }
    }

    private func beginUserAddressEdit() {
        userAddressDraft = savedUserAddress
        isEditingUserAddress = true
    }

    private func commitUserAddress() {
        guard isEditingUserAddress else { return }
        let address = PetUserAddress.normalized(userAddressDraft)
        if savedUserAddress != address { savedUserAddress = address }
        discardUserAddressEdit()
    }

    private func discardUserAddressEdit() {
        isEditingUserAddress = false
        userAddressDraft = ""
    }

    @ViewBuilder
    private func applyStatus(brushChanged: Bool) -> some View {
        let error = state.applyError ?? (state.message.contains("无法") || state.message.contains("失败")
            || state.message.hasPrefix("请输入") ? state.message : nil)
        let pending = brushChanged || state.hasUnappliedAppearance
        let applied = state.applyConfirmed && !pending && error == nil && !state.applying && !state.loadingCustom
        let message = if state.applying {
            "正在应用当前外观…"
        } else if state.loadingCustom {
            "正在载入自定义形象…"
        } else if let error {
            error
        } else if applied {
            "已应用"
        } else {
            pending ? "" : state.message
        }

        if !message.isEmpty {
            let failed = message == error
            HStack(spacing: 5) {
                if applied || failed {
                    Image(systemName: applied ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(applied ? palette.green : palette.red)
                        .accessibilityHidden(true)
                }
                Text(message)
                    .font(WorkbenchTypography.body(applied || failed ? .semibold : .regular))
                    .foregroundStyle(applied || failed ? palette.ink : palette.inkSoft)
                    .lineLimit(1)
                    .help(message)
                    .accessibilityIdentifier("workbench-apply-status")
            }
        }
    }

    private var applyButton: some View {
        let disabled = state.catalog == nil || state.applying || state.loadingCustom ||
            state.editingCustom || state.choosingBreed || state.exportingAppearance
        return Button {
            state.apply()
        } label: {
            HStack(spacing: 5) {
                if state.applying {
                    ProgressView().controlSize(.mini).frame(width: 12, height: 12).accessibilityHidden(true)
                } else {
                    PixelGlyph(kind: .workbenchApply, color: disabled ? palette.inkSoft : workbenchTheme == .sand ? palette.ink : Color(pixelHex: 0xFFF9EC), size: 16)
                }
                Text("应用到桌面")
            }
            .frame(minHeight: 22)
            .fixedSize()
        }
        .workbenchButton(palette: palette, prominent: true)
        .disabled(disabled)
        .keyboardShortcut(.defaultAction)
        .accessibilityIdentifier("workbench-apply")
    }

    private func appearanceBinding(_ key: String) -> Binding<String> {
        Binding(get: { state.appearance[key, default: key == "headphoneColor" ? "natural" : ""] }, set: { value in
            state.appearance[key] = value
            if key == "headphoneColor" {
                selectPreviewAction("listening")
            } else {
                state.refresh()
            }
        })
    }
}

private struct TypingActivitySummary: View {
    @ObservedObject var activity: TypingActivity
    let palette: PixelPalette

    private var duration: String {
        let seconds = Int(activity.today.activeSeconds)
        if seconds >= 3600 { return "\(seconds / 3600) 小时 \(seconds % 3600 / 60) 分" }
        if seconds >= 60 { return "\(seconds / 60) 分 \(seconds % 60) 秒" }
        return "\(seconds) 秒"
    }

    var body: some View {
        HStack(spacing: WorkbenchLayout.controlGap) {
            metric("今日活跃时长", value: duration)
            Rectangle()
                .fill(palette.borderSoft)
                .frame(width: 1, height: 26)
                .accessibilityHidden(true)
            metric("今日按键次数", value: "\(activity.today.keyCount.formatted()) 次")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8).fill(palette.panelAlt))
    }

    private func metric(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(WorkbenchTypography.supporting())
                .foregroundStyle(palette.inkSoft)
            Text(value)
                .font(WorkbenchTypography.body(.semibold)).monospacedDigit()
                .foregroundStyle(palette.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct WorkbenchBrushStatus<Content: View>: View {
    @ObservedObject var editor: PixelEditorModel
    @ViewBuilder let content: (Bool) -> Content

    var body: some View { content(editor.hasChanges) }
}
