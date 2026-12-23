import SwiftData
import XCTest
@testable import PokeTracker

/// Catch chance, stat check, Herba Mystica raids and events (0.8.7).
@MainActor
final class Release087Tests: XCTestCase {
    /// Worked out separately from the formulas on dragonflycave.com/mechanics.
    private let expected: [(Game, Int, String, CatchChance.Situation, Double)] = [
        (.gold, 129, "love", .init(level: 18, hp: .full, status: .paralysis, turn: 1, dark: true, water: .surfing, caught: false, yourLevel: 55, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.335938),
        (.gold, 132, "level", .init(level: 26, hp: .full, status: .sleep, turn: 1, dark: false, water: .fishing, caught: false, yourLevel: 10, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.140625),
        (.gold, 129, "friend", .init(level: 9, hp: .one, status: .sleep, turn: 1, dark: false, water: .surfing, caught: false, yourLevel: 100, love: true, species: 0, badges: 8, power: 0, offGuard: false), 1.000000),
        (.gold, 129, "poke", .init(level: 35, hp: .half, status: .none, turn: 20, dark: false, water: .fishing, caught: true, yourLevel: 55, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.667969),
        (.gold, 135, "heavy", .init(level: 66, hp: .half, status: .paralysis, turn: 1, dark: true, water: .fishing, caught: false, yourLevel: 10, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.066406),
        (.gold, 35, "heavy", .init(level: 26, hp: .full, status: .none, turn: 6, dark: false, water: .none, caught: true, yourLevel: 55, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.171875),
        (.gold, 135, "heavy", .init(level: 18, hp: .half, status: .paralysis, turn: 6, dark: true, water: .none, caught: true, yourLevel: 55, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.066406),
        (.gold, 129, "heavy", .init(level: 50, hp: .one, status: .sleep, turn: 2, dark: false, water: .none, caught: false, yourLevel: 55, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.945312),
        (.gold, 135, "heavy", .init(level: 12, hp: .half, status: .none, turn: 1, dark: true, water: .none, caught: true, yourLevel: 30, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.066406),
        (.gold, 135, "heavy", .init(level: 4, hp: .half, status: .sleep, turn: 20, dark: true, water: .none, caught: false, yourLevel: 55, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.109375),
        (.gold, 35, "friend", .init(level: 26, hp: .one, status: .sleep, turn: 20, dark: true, water: .none, caught: true, yourLevel: 55, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.621094),
        (.gold, 135, "level", .init(level: 12, hp: .full, status: .none, turn: 6, dark: true, water: .surfing, caught: true, yourLevel: 55, love: false, species: 0, badges: 8, power: 0, offGuard: false), 1.000000),
        (.gold, 132, "great", .init(level: 9, hp: .full, status: .sleep, turn: 20, dark: true, water: .none, caught: false, yourLevel: 30, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.109375),
        (.gold, 135, "great", .init(level: 4, hp: .one, status: .sleep, turn: 6, dark: false, water: .fishing, caught: false, yourLevel: 10, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.292969),
        (.ruby, 143, "poke", .init(level: 18, hp: .one, status: .paralysis, turn: 20, dark: false, water: .surfing, caught: false, yourLevel: 55, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.143400),
        (.ruby, 374, "dive", .init(level: 26, hp: .full, status: .none, turn: 1, dark: false, water: .none, caught: true, yourLevel: 30, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.004159),
        (.ruby, 132, "repeat", .init(level: 18, hp: .half, status: .sleep, turn: 2, dark: false, water: .surfing, caught: true, yourLevel: 10, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.624243),
        (.ruby, 132, "repeat", .init(level: 18, hp: .one, status: .sleep, turn: 2, dark: false, water: .none, caught: true, yourLevel: 100, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.999939),
        (.ruby, 374, "poke", .init(level: 66, hp: .one, status: .none, turn: 6, dark: true, water: .fishing, caught: true, yourLevel: 100, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.008305),
        (.ruby, 35, "great", .init(level: 66, hp: .one, status: .paralysis, turn: 1, dark: false, water: .fishing, caught: false, yourLevel: 55, love: true, species: 0, badges: 8, power: 0, offGuard: false), 1.000000),
        (.ruby, 129, "ultra", .init(level: 4, hp: .one, status: .sleep, turn: 2, dark: false, water: .surfing, caught: true, yourLevel: 55, love: true, species: 0, badges: 8, power: 0, offGuard: false), 1.000000),
        (.ruby, 129, "timer", .init(level: 12, hp: .one, status: .paralysis, turn: 1, dark: true, water: .fishing, caught: false, yourLevel: 55, love: false, species: 0, badges: 8, power: 0, offGuard: false), 1.000000),
        (.ruby, 129, "repeat", .init(level: 66, hp: .half, status: .paralysis, turn: 2, dark: true, water: .surfing, caught: false, yourLevel: 10, love: false, species: 0, badges: 8, power: 0, offGuard: false), 1.000000),
        (.ruby, 132, "ultra", .init(level: 4, hp: .half, status: .none, turn: 6, dark: true, water: .surfing, caught: false, yourLevel: 55, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.197519),
        (.ruby, 143, "nest", .init(level: 4, hp: .one, status: .sleep, turn: 6, dark: false, water: .fishing, caught: true, yourLevel: 100, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.784617),
        (.ruby, 374, "poke", .init(level: 18, hp: .half, status: .paralysis, turn: 6, dark: true, water: .none, caught: true, yourLevel: 100, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.012345),
        (.ruby, 135, "nest", .init(level: 9, hp: .full, status: .paralysis, turn: 20, dark: true, water: .surfing, caught: true, yourLevel: 100, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.279726),
        (.ruby, 35, "poke", .init(level: 26, hp: .half, status: .none, turn: 1, dark: false, water: .none, caught: false, yourLevel: 55, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.409575),
        (.soulSilver, 143, "quick", .init(level: 50, hp: .full, status: .paralysis, turn: 20, dark: false, water: .fishing, caught: false, yourLevel: 30, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.049039),
        (.soulSilver, 129, "ultra", .init(level: 12, hp: .half, status: .sleep, turn: 20, dark: true, water: .surfing, caught: false, yourLevel: 30, love: false, species: 0, badges: 8, power: 0, offGuard: false), 1.000000),
        (.soulSilver, 132, "great", .init(level: 26, hp: .half, status: .paralysis, turn: 20, dark: false, water: .fishing, caught: false, yourLevel: 30, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.234164),
        (.soulSilver, 135, "timer", .init(level: 66, hp: .one, status: .sleep, turn: 2, dark: false, water: .surfing, caught: true, yourLevel: 30, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.409575),
        (.soulSilver, 35, "poke", .init(level: 12, hp: .full, status: .paralysis, turn: 1, dark: true, water: .surfing, caught: false, yourLevel: 55, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.336947),
        (.soulSilver, 143, "dusk", .init(level: 12, hp: .one, status: .paralysis, turn: 2, dark: false, water: .surfing, caught: false, yourLevel: 30, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.143400),
        (.soulSilver, 143, "nest", .init(level: 66, hp: .half, status: .paralysis, turn: 6, dark: true, water: .fishing, caught: true, yourLevel: 30, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.106609),
        (.soulSilver, 143, "timer", .init(level: 9, hp: .one, status: .none, turn: 20, dark: false, water: .fishing, caught: true, yourLevel: 55, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.279726),
        (.soulSilver, 129, "love", .init(level: 9, hp: .half, status: .paralysis, turn: 6, dark: false, water: .none, caught: true, yourLevel: 30, love: true, species: 0, badges: 8, power: 0, offGuard: false), 1.000000),
        (.soulSilver, 374, "repeat", .init(level: 50, hp: .one, status: .paralysis, turn: 6, dark: false, water: .none, caught: false, yourLevel: 10, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.012345),
        (.soulSilver, 35, "level", .init(level: 50, hp: .half, status: .sleep, turn: 1, dark: false, water: .surfing, caught: true, yourLevel: 55, love: false, species: 0, badges: 8, power: 0, offGuard: false), 1.000000),
        (.soulSilver, 374, "lure", .init(level: 4, hp: .one, status: .none, turn: 20, dark: false, water: .surfing, caught: false, yourLevel: 30, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.008305),
        (.soulSilver, 143, "moon", .init(level: 26, hp: .one, status: .none, turn: 2, dark: false, water: .surfing, caught: true, yourLevel: 55, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.106609),
        (.soulSilver, 374, "timer", .init(level: 18, hp: .one, status: .sleep, turn: 6, dark: false, water: .none, caught: true, yourLevel: 55, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.025598),
        (.black, 132, "repeat", .init(level: 18, hp: .half, status: .none, turn: 2, dark: true, water: .fishing, caught: true, yourLevel: 10, love: true, species: 200, badges: 8, power: 0, offGuard: false), 0.396980),
        (.black, 143, "great", .init(level: 18, hp: .one, status: .sleep, turn: 1, dark: false, water: .none, caught: false, yourLevel: 10, love: true, species: 200, badges: 8, power: 0, offGuard: false), 0.487530),
        (.black, 35, "net", .init(level: 50, hp: .full, status: .paralysis, turn: 6, dark: true, water: .fishing, caught: false, yourLevel: 30, love: false, species: 700, badges: 8, power: 0, offGuard: false), 0.440185),
        (.black, 132, "great", .init(level: 35, hp: .half, status: .paralysis, turn: 2, dark: false, water: .fishing, caught: false, yourLevel: 30, love: true, species: 40, badges: 8, power: 0, offGuard: false), 0.312691),
        (.black, 143, "ultra", .init(level: 18, hp: .full, status: .none, turn: 20, dark: false, water: .surfing, caught: false, yourLevel: 30, love: false, species: 200, badges: 8, power: 0, offGuard: false), 0.132199),
        (.black, 129, "timer", .init(level: 66, hp: .one, status: .paralysis, turn: 2, dark: false, water: .surfing, caught: true, yourLevel: 10, love: false, species: 700, badges: 8, power: 0, offGuard: false), 1.000000),
        (.black, 35, "repeat", .init(level: 35, hp: .full, status: .paralysis, turn: 2, dark: true, water: .none, caught: true, yourLevel: 10, love: true, species: 40, badges: 8, power: 0, offGuard: false), 0.914612),
        (.black, 374, "dive", .init(level: 18, hp: .full, status: .sleep, turn: 6, dark: true, water: .surfing, caught: false, yourLevel: 30, love: false, species: 40, badges: 8, power: 0, offGuard: false), 0.079715),
        (.black, 143, "quick", .init(level: 12, hp: .one, status: .paralysis, turn: 1, dark: true, water: .none, caught: true, yourLevel: 10, love: false, species: 40, badges: 8, power: 0, offGuard: false), 0.795703),
        (.black, 132, "great", .init(level: 9, hp: .half, status: .sleep, turn: 2, dark: false, water: .none, caught: false, yourLevel: 10, love: false, species: 200, badges: 8, power: 0, offGuard: false), 0.465598),
        (.black, 143, "timer", .init(level: 66, hp: .one, status: .sleep, turn: 2, dark: true, water: .none, caught: true, yourLevel: 30, love: false, species: 200, badges: 8, power: 0, offGuard: false), 0.439977),
        (.black, 143, "repeat", .init(level: 66, hp: .full, status: .none, turn: 6, dark: false, water: .none, caught: true, yourLevel: 30, love: true, species: 40, badges: 8, power: 0, offGuard: false), 0.178201),
        (.black, 129, "dive", .init(level: 4, hp: .one, status: .none, turn: 2, dark: true, water: .fishing, caught: true, yourLevel: 10, love: false, species: 40, badges: 8, power: 0, offGuard: false), 1.000000),
        (.black, 135, "timer", .init(level: 18, hp: .one, status: .sleep, turn: 20, dark: false, water: .fishing, caught: false, yourLevel: 10, love: true, species: 200, badges: 8, power: 0, offGuard: false), 1.000000),
        (.x, 374, "quick", .init(level: 66, hp: .half, status: .sleep, turn: 6, dark: true, water: .fishing, caught: false, yourLevel: 10, love: true, species: 700, badges: 8, power: 0, offGuard: false), 0.055726),
        (.x, 135, "dive", .init(level: 18, hp: .full, status: .paralysis, turn: 6, dark: true, water: .surfing, caught: false, yourLevel: 30, love: true, species: 700, badges: 8, power: 0, offGuard: false), 0.462900),
        (.x, 129, "great", .init(level: 50, hp: .full, status: .none, turn: 2, dark: false, water: .surfing, caught: false, yourLevel: 100, love: true, species: 200, badges: 8, power: 0, offGuard: false), 0.618062),
        (.x, 35, "timer", .init(level: 9, hp: .full, status: .paralysis, turn: 2, dark: false, water: .surfing, caught: true, yourLevel: 55, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.486245),
        (.x, 374, "dusk", .init(level: 35, hp: .one, status: .paralysis, turn: 1, dark: true, water: .none, caught: false, yourLevel: 30, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.123100),
        (.x, 374, "quick", .init(level: 35, hp: .full, status: .paralysis, turn: 1, dark: true, water: .none, caught: false, yourLevel: 30, love: false, species: 40, badges: 8, power: 0, offGuard: false), 0.071030),
        (.x, 374, "timer", .init(level: 35, hp: .one, status: .none, turn: 2, dark: true, water: .fishing, caught: false, yourLevel: 55, love: false, species: 700, badges: 8, power: 0, offGuard: false), 0.044818),
        (.x, 129, "timer", .init(level: 4, hp: .half, status: .none, turn: 1, dark: true, water: .none, caught: true, yourLevel: 10, love: true, species: 200, badges: 8, power: 0, offGuard: false), 0.758176),
        (.x, 129, "dusk", .init(level: 9, hp: .full, status: .sleep, turn: 1, dark: false, water: .surfing, caught: true, yourLevel: 10, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.872554),
        (.x, 135, "net", .init(level: 9, hp: .one, status: .sleep, turn: 1, dark: false, water: .none, caught: true, yourLevel: 55, love: false, species: 40, badges: 8, power: 0, offGuard: false), 0.544203),
        (.x, 374, "repeat", .init(level: 4, hp: .one, status: .none, turn: 20, dark: true, water: .surfing, caught: false, yourLevel: 10, love: false, species: 40, badges: 8, power: 0, offGuard: false), 0.034659),
        (.x, 143, "poke", .init(level: 26, hp: .one, status: .none, turn: 6, dark: true, water: .fishing, caught: false, yourLevel: 10, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.174544),
        (.x, 129, "timer", .init(level: 18, hp: .half, status: .paralysis, turn: 1, dark: true, water: .surfing, caught: true, yourLevel: 55, love: false, species: 200, badges: 8, power: 0, offGuard: false), 1.000000),
        (.x, 374, "dive", .init(level: 66, hp: .half, status: .sleep, turn: 1, dark: false, water: .fishing, caught: true, yourLevel: 100, love: false, species: 200, badges: 8, power: 0, offGuard: false), 0.137745),
        (.ultraSun, 129, "beast", .init(level: 12, hp: .half, status: .sleep, turn: 2, dark: false, water: .fishing, caught: false, yourLevel: 30, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.261100),
        (.ultraSun, 794, "ultra", .init(level: 50, hp: .one, status: .paralysis, turn: 1, dark: false, water: .surfing, caught: true, yourLevel: 10, love: false, species: 700, badges: 8, power: 0, offGuard: false), 0.068922),
        (.ultraSun, 132, "poke", .init(level: 35, hp: .full, status: .paralysis, turn: 20, dark: true, water: .fishing, caught: true, yourLevel: 30, love: false, species: 700, badges: 8, power: 0, offGuard: false), 0.146945),
        (.ultraSun, 794, "dusk", .init(level: 4, hp: .full, status: .sleep, turn: 1, dark: true, water: .surfing, caught: true, yourLevel: 100, love: false, species: 200, badges: 8, power: 0, offGuard: false), 0.042254),
        (.ultraSun, 129, "beast", .init(level: 50, hp: .full, status: .paralysis, turn: 20, dark: false, water: .fishing, caught: false, yourLevel: 10, love: false, species: 40, badges: 8, power: 0, offGuard: false), 0.107606),
        (.ultraSun, 143, "nest", .init(level: 26, hp: .full, status: .none, turn: 2, dark: false, water: .none, caught: true, yourLevel: 30, love: false, species: 200, badges: 8, power: 0, offGuard: false), 0.107773),
        (.ultraSun, 374, "quick", .init(level: 9, hp: .half, status: .paralysis, turn: 1, dark: false, water: .surfing, caught: true, yourLevel: 100, love: false, species: 0, badges: 8, power: 0, offGuard: false), 0.121120),
        (.ultraSun, 129, "level", .init(level: 35, hp: .one, status: .paralysis, turn: 1, dark: true, water: .none, caught: false, yourLevel: 55, love: false, species: 700, badges: 8, power: 0, offGuard: false), 1.000000),
        (.ultraSun, 129, "heavy", .init(level: 9, hp: .half, status: .paralysis, turn: 1, dark: true, water: .surfing, caught: false, yourLevel: 10, love: true, species: 700, badges: 8, power: 0, offGuard: false), 0.969032),
        (.ultraSun, 794, "beast", .init(level: 26, hp: .one, status: .sleep, turn: 20, dark: false, water: .fishing, caught: true, yourLevel: 10, love: true, species: 700, badges: 8, power: 0, offGuard: false), 1.000000),
        (.ultraSun, 132, "lure", .init(level: 26, hp: .half, status: .paralysis, turn: 20, dark: false, water: .none, caught: false, yourLevel: 30, love: false, species: 700, badges: 8, power: 0, offGuard: false), 0.250828),
        (.ultraSun, 132, "dive", .init(level: 4, hp: .one, status: .paralysis, turn: 2, dark: false, water: .none, caught: false, yourLevel: 55, love: false, species: 700, badges: 8, power: 0, offGuard: false), 0.333281),
        (.ultraSun, 794, "lure", .init(level: 9, hp: .one, status: .paralysis, turn: 6, dark: false, water: .none, caught: true, yourLevel: 10, love: false, species: 40, badges: 8, power: 0, offGuard: false), 0.064836),
        (.ultraSun, 132, "level", .init(level: 50, hp: .one, status: .none, turn: 20, dark: true, water: .none, caught: false, yourLevel: 100, love: false, species: 200, badges: 8, power: 0, offGuard: false), 0.658381),
        (.sword, 374, "timer", .init(level: 26, hp: .half, status: .sleep, turn: 2, dark: false, water: .surfing, caught: true, yourLevel: 30, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.063792),
        (.sword, 143, "nest", .init(level: 12, hp: .half, status: .none, turn: 2, dark: true, water: .none, caught: true, yourLevel: 100, love: true, species: 40, badges: 8, power: 0, offGuard: false), 0.456555),
        (.sword, 132, "love", .init(level: 26, hp: .full, status: .none, turn: 2, dark: true, water: .none, caught: false, yourLevel: 55, love: false, species: 700, badges: 8, power: 0, offGuard: false), 0.106108),
        (.sword, 135, "dream", .init(level: 50, hp: .full, status: .none, turn: 20, dark: false, water: .surfing, caught: true, yourLevel: 10, love: false, species: 700, badges: 8, power: 0, offGuard: false), 0.130442),
        (.sword, 143, "lure", .init(level: 26, hp: .one, status: .sleep, turn: 1, dark: true, water: .surfing, caught: false, yourLevel: 10, love: false, species: 40, badges: 8, power: 0, offGuard: false), 0.355149),
        (.sword, 132, "ultra", .init(level: 26, hp: .one, status: .sleep, turn: 20, dark: false, water: .fishing, caught: false, yourLevel: 55, love: true, species: 200, badges: 8, power: 0, offGuard: false), 0.768112),
        (.sword, 135, "ultra", .init(level: 9, hp: .half, status: .sleep, turn: 6, dark: false, water: .none, caught: true, yourLevel: 55, love: true, species: 700, badges: 8, power: 0, offGuard: false), 1.000000),
        (.sword, 794, "fast", .init(level: 9, hp: .one, status: .sleep, turn: 20, dark: false, water: .surfing, caught: false, yourLevel: 30, love: false, species: 200, badges: 8, power: 0, offGuard: false), 0.171426),
        (.sword, 374, "nest", .init(level: 18, hp: .one, status: .none, turn: 20, dark: false, water: .surfing, caught: false, yourLevel: 10, love: true, species: 200, badges: 8, power: 0, offGuard: false), 0.077401),
        (.sword, 143, "poke", .init(level: 4, hp: .full, status: .none, turn: 2, dark: false, water: .surfing, caught: false, yourLevel: 30, love: false, species: 40, badges: 8, power: 0, offGuard: false), 0.159228),
        (.sword, 35, "great", .init(level: 4, hp: .full, status: .paralysis, turn: 6, dark: false, water: .surfing, caught: true, yourLevel: 100, love: false, species: 40, badges: 8, power: 0, offGuard: false), 1.000000),
        (.sword, 35, "fast", .init(level: 4, hp: .half, status: .none, turn: 1, dark: true, water: .none, caught: false, yourLevel: 100, love: false, species: 0, badges: 8, power: 0, offGuard: false), 1.000000),
        (.sword, 794, "nest", .init(level: 26, hp: .one, status: .paralysis, turn: 20, dark: true, water: .surfing, caught: false, yourLevel: 55, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.065316),
        (.sword, 132, "moon", .init(level: 18, hp: .full, status: .none, turn: 6, dark: true, water: .surfing, caught: true, yourLevel: 10, love: true, species: 0, badges: 8, power: 0, offGuard: false), 0.113417),
        (.scarlet, 135, "dive", .init(level: 26, hp: .one, status: .paralysis, turn: 20, dark: false, water: .none, caught: false, yourLevel: 55, love: false, species: 40, badges: 5, power: 1, offGuard: false), 0.402995),
        (.scarlet, 374, "repeat", .init(level: 26, hp: .full, status: .none, turn: 2, dark: false, water: .fishing, caught: false, yourLevel: 30, love: true, species: 200, badges: 5, power: 2, offGuard: false), 0.018528),
        (.scarlet, 35, "poke", .init(level: 12, hp: .half, status: .paralysis, turn: 6, dark: false, water: .none, caught: false, yourLevel: 100, love: true, species: 0, badges: 0, power: 1, offGuard: true), 1.000000),
        (.scarlet, 129, "ultra", .init(level: 66, hp: .half, status: .sleep, turn: 1, dark: false, water: .fishing, caught: false, yourLevel: 100, love: false, species: 700, badges: 5, power: 0, offGuard: false), 1.000000),
        (.scarlet, 135, "dream", .init(level: 66, hp: .half, status: .none, turn: 20, dark: true, water: .surfing, caught: false, yourLevel: 55, love: false, species: 200, badges: 0, power: 0, offGuard: true), 0.090503),
        (.scarlet, 135, "level", .init(level: 26, hp: .half, status: .paralysis, turn: 1, dark: false, water: .surfing, caught: true, yourLevel: 55, love: true, species: 0, badges: 8, power: 1, offGuard: true), 1.000000),
        (.scarlet, 143, "fast", .init(level: 50, hp: .full, status: .sleep, turn: 6, dark: false, water: .none, caught: true, yourLevel: 55, love: false, species: 700, badges: 5, power: 1, offGuard: false), 0.180744),
        (.scarlet, 132, "dive", .init(level: 18, hp: .full, status: .none, turn: 20, dark: false, water: .fishing, caught: true, yourLevel: 100, love: true, species: 200, badges: 8, power: 0, offGuard: false), 0.263750),
        (.scarlet, 374, "poke", .init(level: 4, hp: .full, status: .none, turn: 2, dark: true, water: .fishing, caught: false, yourLevel: 10, love: true, species: 0, badges: 5, power: 0, offGuard: true), 0.057050),
        (.scarlet, 132, "timer", .init(level: 12, hp: .one, status: .none, turn: 1, dark: false, water: .surfing, caught: false, yourLevel: 100, love: false, species: 700, badges: 5, power: 2, offGuard: false), 0.337251),
        (.scarlet, 35, "heavy", .init(level: 12, hp: .half, status: .sleep, turn: 2, dark: true, water: .fishing, caught: true, yourLevel: 55, love: false, species: 0, badges: 2, power: 0, offGuard: true), 1.000000),
        (.scarlet, 129, "dive", .init(level: 35, hp: .full, status: .paralysis, turn: 6, dark: false, water: .none, caught: true, yourLevel: 100, love: false, species: 200, badges: 0, power: 2, offGuard: false), 0.524075),
        (.scarlet, 374, "level", .init(level: 35, hp: .full, status: .paralysis, turn: 2, dark: false, water: .none, caught: true, yourLevel: 30, love: false, species: 200, badges: 8, power: 2, offGuard: false), 0.025106),
        (.scarlet, 143, "dive", .init(level: 4, hp: .half, status: .sleep, turn: 1, dark: false, water: .fishing, caught: true, yourLevel: 100, love: false, species: 40, badges: 5, power: 0, offGuard: false), 1.000000)
    ]

    func testCatchChances() throws {
        for (game, id, ball, s, chance) in expected {
            let c = try XCTUnwrap(CatchChance(XCTUnwrap(Pokedex.shared.entry(id)), in: game))
            XCTAssertEqual(c.chance(ball, s), chance, accuracy: 0.00002, "\(game) \(id) \(ball) \(s)")
        }
    }

    func testCatchRatesPerGame() throws {
        let rayquaza = try XCTUnwrap(Pokedex.shared.entry(384)), necrozma = try XCTUnwrap(Pokedex.shared.entry(800))
        XCTAssertEqual([Game.emerald, .x, .omegaRuby, .sword, .scarlet].map { CatchChance(rayquaza, in: $0)?.rate }, [3, 3, 45, 45, 3])
        XCTAssertEqual([Game.sun, .ultraSun].map { CatchChance(necrozma, in: $0)?.rate }, [3, 255])
        // A game without a known formula shows nothing rather than a guess.
        for g in [Game.letsGoEevee, .legendsArceus, .legendsZA, .colosseum, .xd] { XCTAssertNil(CatchChance(rayquaza, in: g)) }
        for g in CatchChance.games {
            let balls = CatchChance.balls(in: g).map(\.id)
            XCTAssertTrue(balls.contains("poke") && balls.contains("master"), g.rawValue)
        }
        XCTAssertEqual(CatchChanceView.percent(1), "100 %")
    }

    func testStats() throws {
        // Garchomp, level 78, Adamant, from the common worked example of the formula.
        let g = try XCTUnwrap(StatCheck(pokemonID: 445, game: .platinum, level: 78, nature: Nature.named("adamant")))
        let ivs = [24, 12, 30, 16, 23, 5], evs = [74, 190, 91, 48, 84, 23], stats = [289, 278, 193, 135, 171, 171]
        for i in 0..<6 {
            XCTAssertEqual(g.value(i, iv: ivs[i], ev: evs[i]), stats[i], Facts.statNames[i])
            XCTAssertTrue(try XCTUnwrap(g.ivs(i, value: stats[i], ev: evs[i])).contains(ivs[i]))
        }
        XCTAssertNil(g.ivs(0, value: 1, ev: 0))
        // Generation 2 at level 100 with everything: Mewtwo has 416 HP and 406 Special Attack.
        let m = try XCTUnwrap(StatCheck(pokemonID: 150, game: .gold, level: 100, nature: nil))
        XCTAssertEqual(m.value(0, iv: 15, ev: 65_535), 415)
        XCTAssertEqual(m.value(3, iv: 15, ev: 65_535), 406)
        XCTAssertEqual(StatCheck(pokemonID: 292, game: .emerald, level: 50, nature: nil)?.value(0, iv: 31, ev: 252), 1)
        XCTAssertNil(StatCheck(pokemonID: 25, game: .letsGoPikachu, level: 50, nature: nil))
    }

    func testHerba() {
        let h = Herba.shared
        XCTAssertEqual(h.kinds.count, 5)
        XCTAssertEqual(h.raids.count, 266)
        XCTAssertEqual(h.chance(stars: 6), 3)
        XCTAssertEqual(h.raids(kind: nil, stars: 5).first?.k.count, 5)
        XCTAssertTrue(h.raids(kind: 1, stars: 6, area: "paldea").allSatisfy { $0.k.contains(1) && $0.a == "paldea" })
        XCTAssertFalse(h.raids(kind: nil, stars: 5, game: .scarlet).contains { $0.game == .violet })
        XCTAssertTrue(h.raids.allSatisfy { Pokedex.shared.entry($0.p) != nil })
    }

    func testEventList() throws {
        let list = EventList.shared
        XCTAssertEqual(list.all.count, 1805)
        XCTAssertEqual(Set(list.all.map(\.id)).count, list.all.count)
        for e in list.all {
            XCTAssertNotNil(Pokedex.shared.entry(e.pokemon), e.id)
            XCTAssertFalse(e.games.isEmpty, e.id)
            if let b = e.ball { XCTAssertNotNil(Ball.named(b), e.id) }
        }
        let worlds = try XCTUnwrap(list.event("6-en-0586-150s"))
        XCTAssertTrue(worlds.matches("mewtwo 07266") && worlds.matches("play!") && worlds.shiny)
        XCTAssertFalse(worlds.matches("mew zzz"))
    }

    func testLinkingFillsWhatIsEmpty() throws {
        let e = try XCTUnwrap(EventList.shared.event("6-en-0586-150s"))
        var d = CatchDraft(pokemonID: nil, shiny: false, game: .scarlet, profileID: nil)
        d.ball = "poke"
        d.change(event: e.id)
        XCTAssertEqual(d.pokemonID, 150)
        XCTAssertTrue(d.shiny && e.games.contains(d.game))
        XCTAssertEqual(d.ball, "poke")
        XCTAssertEqual(d.details.level, 100)
        XCTAssertEqual(d.collector.trainer, "Play! 2016")
        XCTAssertEqual(d.collector.trainerID, "07266")
        let r = try XCTUnwrap(d.record())
        XCTAssertEqual(r.event, e.id)
        XCTAssertEqual(CatchDraft(r), d)
        d.change(event: nil)
        d.apply(to: r)
        XCTAssertNil(r.event)
        XCTAssertEqual(r.eventRaw, "")
    }

    func testEventInSyncAndFilters() throws {
        let a = try LiveSyncTests.Device(), b = try LiveSyncTests.Device()
        let r = CaughtRecord(pokemonID: 151, isShiny: false, game: .soulSilver, method: nil)
        XCTAssertNil(r.eventRaw)
        a.context.insert(r)
        r.event = EventList.other
        try a.send(b)
        func other() throws -> CaughtRecord { try XCTUnwrap(b.context.fetch(FetchDescriptor<CaughtRecord>()).first) }
        XCTAssertEqual(try other().event, EventList.other)
        var filter = CollectionFilter()
        filter.isEvent = true
        XCTAssertTrue(filter.matches(try other()))
        XCTAssertEqual(try JSONDecoder().decode(CollectionFilter.self, from: JSONEncoder().encode(filter)), filter)
        r.event = nil
        try a.send(b)
        XCTAssertNil(try other().event)
        XCTAssertFalse(filter.matches(try other()))
    }
}
