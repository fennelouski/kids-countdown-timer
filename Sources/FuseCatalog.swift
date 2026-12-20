import SwiftUI

/// One stable ID per scene. Renderer IDs follow this order; saved timers use Theme strings.
enum FuseStyle: Int, CaseIterable, Equatable {
    case pumpkin, candy, lantern, pinball, dragon, pinata, rocket, carnival, disco, moonflower, fireflyHeart, campfire, fox, northStar, paperBoat, popcorn, bubbleBath, pancakes, robotWake, goose, sockMonster, domino, marble, brickTower, jigsaw, paintSpill, snowHouse, gingerbread, springEggs, treasureChest, santaSleigh, christmasTree
    private static let themes: [Theme] = [.pumpkin, .candyCane, .lantern, .fusePinball, .fuseDragon, .fusePinata, .fuseRocket, .fuseCarnival, .fuseDisco, .fuseMoonflower, .fuseFireflyHeart, .fuseCampfire, .fuseFox, .fuseNorthStar, .fusePaperBoat, .fusePopcorn, .fuseBubbleBath, .fusePancakes, .fuseRobotWake, .fuseGoose, .fuseSockMonster, .fuseDomino, .fuseMarble, .fuseBrickTower, .fuseJigsaw, .fusePaintSpill, .fuseSnowHouse, .fuseGingerbread, .fuseSpringEggs, .fuseTreasureChest, .fuseSantaSleigh, .fuseChristmasTree]

    init?(theme: Theme) {
        guard let index = Self.themes.firstIndex(of: theme), let style = Self(rawValue: index) else { return nil }
        self = style
    }
    var theme: Theme { Self.themes[rawValue] }
    var artworkName: String { String(format: "hero-%02d", rawValue + 1) }

    private static let catalog: [(String,String,UInt32)] = [
        ("Pumpkin Glow", "flame", 0xEA6C24),
        ("Candy Cane Snow", "snowflake", 0x93E7FF),
        ("Lantern Trail", "lamp.table", 0xE2AD59),
        ("Pinball Jackpot", "circle.grid.cross", 0x9EE9FF),
        ("Dragon Parade", "lizard", 0xEE534B),
        ("Birthday Piñata", "star", 0xE87ABB),
        ("Rocket Garden", "paperplane", 0x8FBBF5),
        ("Carnival Wheel", "lightbulb", 0xF6975B),
        ("Disco Ball", "sparkles", 0xBDB0F9),
        ("Moonflower", "camera.macro", 0xE7E7D4),
        ("Firefly Heart", "heart", 0xFFE972),
        ("Campfire", "flame.fill", 0xEB773D),
        ("Fox and Dandelion", "hare", 0xE3A267),
        ("North Star", "star.fill", 0xDAD8F8),
        ("Paper Boat", "sailboat", 0x83D6FB),
        ("Popcorn Parade", "popcorn", 0xF6CA81),
        ("Bubble Bath", "bathtub", 0xF1CE55),
        ("Pancake Flip", "fork.knife", 0xD99238),
        ("Robot Wake-Up", "cpu", 0x8BE4D5),
        ("Goose Crossing", "bird", 0xF6EFD8),
        ("Sock Monster", "washer", 0xFFB4DC),
        ("Domino Rainbow", "rectangle.portrait", 0x6FBCEF),
        ("Marble Delivery", "circle.fill", 0x75E8DC),
        ("Brick Tower", "square.stack.3d.up", 0xF88162),
        ("Jigsaw Sky", "puzzlepiece", 0x8DE0AE),
        ("Paint Spill", "paintbrush", 0x9565EF),
        ("Snow Globe", "snowflake.circle", 0xB7D8F8),
        ("Gingerbread House", "house", 0xC17B52),
        ("Spring Eggs", "egg", 0x9EE1A1),
        ("Treasure Chest", "shippingbox", 0xF4B66C),
        ("Santa’s Sleigh", "gift.fill", 0xEC6347),
        ("Christmas Tree", "tree.fill", 0x85C582),
    ]
    var title: String { Self.catalog[rawValue].0 }
    var icon: String { Self.catalog[rawValue].1 }
    var tint: SIMD3<Float> {
        let rgb = Self.catalog[rawValue].2
        return SIMD3(Float((rgb >> 16) & 255) / 255, Float((rgb >> 8) & 255) / 255, Float(rgb & 255) / 255)
    }
    var colors: (Color, Color) {
        let a = tint
        return (.init(red: Double(a.x)*0.19, green: Double(a.y)*0.20, blue: Double(a.z)*0.27),
                .init(red: Double(a.x), green: Double(a.y), blue: Double(a.z)))
    }
}
