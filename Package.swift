// swift-tools-version: 6.0
import PackageDescription
import Foundation
let package = Package(
    name: "Miracle", platforms: [.macOS(.v13)],
    products: [.executable(name: "Miracle", targets: ["Miracle"])],
    targets: [
        .systemLibrary(name: "CArchive", path: "Core/CArchive"),
        .executableTarget(name: "Miracle", dependencies: ["CArchive"], path: ".", exclude: ["Resources/Engines", "assets", "Resources/AppIcon.iconset", "Core/CArchive", "Miracle.xcodeproj", "Tests", "Resources/AppIcon.icns", "Resources/BrandLogo.png", "Resources/Info.plist", "Resources/Licenses", "Resources/Miracle.entitlements", "Resources/Miracle-Bridging-Header.h", "Resources/OfficeEngine.entitlements", "Windows", "website", "LICENSE", "NOTICE.md", "vercel.json", "Scripts", "Docs", "README.md", "CHANGELOG.md", "output"].filter { FileManager.default.fileExists(atPath:$0) }, sources: ["App", "Core", "Engines", "Services", "Features", "Persistence", "Shared"], resources: [.copy("Resources/TeX"),.copy("Resources/OptionProfiles.json"),.copy("Resources/ToolCatalog.json"),.copy("Resources/ContextActions.json")], linkerSettings: [.linkedLibrary("sqlite3"), .linkedLibrary("archive")]),
        .testTarget(name: "MiracleTests", dependencies: ["Miracle"], path: "Tests/Unit")
    ], swiftLanguageModes: [.v6]
)
