// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Lastik",
    platforms: [.macOS(.v14)],
    targets: [
        // Ядро: поиск остатков и удаление в Корзину (без окон, проверяется из терминала)
        .target(name: "LastikCore", path: "Sources/LastikCore"),
        // Само приложение
        .executableTarget(name: "Lastik", dependencies: ["LastikCore"], path: "Sources/Lastik"),
        // Служебная консоль для проверки ядра (в приложение не входит)
        .executableTarget(name: "lastik-cli", dependencies: ["LastikCore"], path: "Sources/lastik-cli"),
    ]
)
