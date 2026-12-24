import Foundation
import Testing
@testable import GriddleLib

/// With no modifiers, plain letter keys would become global hotkeys.
@Suite("Modifier settings")
struct ModifierConfigTests {
    private func store(_ keys: [String]) -> ConfigStore {
        var config = GriddleConfig.default
        config.modifier.keys = keys
        return ConfigStore(config: config)
    }

    @Test("the last modifier can't be turned off")
    func lastModifier() {
        let store = store(["ctrl", "alt"])
        #expect(store.canTurnOffModifier("alt"))
        store.setModifier("alt", isOn: false)
        #expect(store.config.modifier.keys == ["ctrl"])

        #expect(!store.canTurnOffModifier("ctrl"))
        store.setModifier("ctrl", isOn: false)
        #expect(store.config.modifier.keys == ["ctrl"])
    }

    @Test("a different modifier can replace the last one")
    func replaceModifier() {
        let store = store(["ctrl"])
        store.setModifier("cmd", isOn: true)
        store.setModifier("ctrl", isOn: false)
        #expect(store.config.modifier.keys == ["cmd"])
    }

    @Test("an unrecognised key doesn't count as a modifier")
    func unrecognisedKey() {
        #expect(!store(["ctrl", "option"]).canTurnOffModifier("ctrl"))
    }

    @Test("a loaded config with no usable modifier gets the defaults",
          arguments: [[], ["shift"], ["option"]])
    func loadWithoutModifiers(keys: [String]) throws {
        #expect(try load(keys) == ["ctrl", "alt"])
    }

    @Test("a loaded config keeps its modifiers", arguments: [["cmd"], ["CTRL"], ["alt", "cmd"]])
    func loadWithModifiers(keys: [String]) throws {
        #expect(try load(keys) == keys)
    }

    private func load(_ keys: [String]) throws -> [String] {
        let data = try JSONEncoder().encode(store(keys).config)
        return try JSONDecoder().decode(GriddleConfig.self, from: data).modifier.keys
    }
}
