// swift-tools-version: 6.0
import PackageDescription

// The optional account: sign in with Google or Apple through Supabase Auth, sign out, delete the
// account. Two libraries, so the logic runs under `swift test` on a Mac with no network and no SDK:
// KeptAccount holds the states, the results and the repository, written against a small protocol;
// KeptAccountSupabase is that protocol on supabase-swift, plus the Google and Apple sheets.
//
// The SDK versions are exact: the app's project is generated, so no resolved file of its own pins them.
let package = Package(
    name: "KeptAccount",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "KeptAccount", targets: ["KeptAccount"]),
        .library(name: "KeptAccountSupabase", targets: ["KeptAccountSupabase"]),
    ],
    dependencies: [
        .package(path: "../KeptCore"),
        .package(url: "https://github.com/supabase/supabase-swift", exact: "2.55.8"),
        .package(url: "https://github.com/google/GoogleSignIn-iOS", exact: "10.1.0"),
    ],
    targets: [
        .target(name: "KeptAccount", dependencies: ["KeptCore"]),
        .target(
            name: "KeptAccountSupabase",
            dependencies: [
                "KeptAccount",
                .product(name: "Auth", package: "supabase-swift"),
                .product(name: "PostgREST", package: "supabase-swift"),
                .product(name: "GoogleSignIn", package: "GoogleSignIn-iOS", condition: .when(platforms: [.iOS])),
            ]
        ),
        // Helpers the two test targets share.
        .target(name: "KeptAccountTestSupport", dependencies: ["KeptAccount"], path: "Tests/KeptAccountTestSupport"),
        .testTarget(
            name: "KeptAccountTests",
            dependencies: ["KeptAccount", "KeptAccountTestSupport", .product(name: "KeptCore", package: "KeptCore")]
        ),
        // Drives supabase-swift itself, over a faked network and an in-memory session store.
        .testTarget(
            name: "KeptAccountSupabaseTests",
            dependencies: [
                "KeptAccountSupabase",
                "KeptAccount",
                "KeptAccountTestSupport",
                .product(name: "KeptCore", package: "KeptCore"),
                .product(name: "Auth", package: "supabase-swift"),
            ]
        ),
    ]
)
