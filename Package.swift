// swift-tools-version:5.9
import PackageDescription

// 앱의 계산 부분만 떼어 Xcode 없이 `swift test`로 확인하기 위한 패키지. 앱은 Still.xcodeproj로 빌드한다.
let package = Package(
    name: "StillCore",
    targets: [
        .target(name: "StillCore", path: "Still/Core"),
        .testTarget(name: "StillCoreTests", dependencies: ["StillCore"], path: "CoreTests"),
    ]
)
