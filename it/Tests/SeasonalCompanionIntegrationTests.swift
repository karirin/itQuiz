import Foundation

@main
enum SeasonalCompanionIntegrationTests {
    static func main() throws {
        let aliases = try JSONDecoder().decode([String: String].self,
            from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        let companions = [LimitedGachaEvent.rainySeason, .tanabata].flatMap(\.companions)
        precondition(companions.count == 26)
        precondition(Set(aliases.keys) == Set(companions.map(\.name)))
        precondition(Set(OtomoSkill.seasonalSkillTemplates.keys) == Set(aliases.keys))
        for companion in companions {
            let skill = OtomoSkill(companionName: companion.name)!
            precondition(skill.rawValue == aliases[companion.name], "Client/server skill mismatch: \(companion.name)")
            precondition(!skill.details.title.isEmpty && !skill.details.description.isEmpty)
            precondition(OtomoSkill(companionName: " \(companion.name.decomposedStringWithCanonicalMapping)\n") == skill)
            if let base = companion.baseCompanionName {
                precondition(skill == OtomoSkill(companionName: base), "Costume must inherit its base skill")
            }
            var battle = OtomoBattle(skill: skill, maxHP: 200)
            _ = battle.correct(.init(hp: 200, maxHP: 200, attack: 40,
                                      enemyHP: 1000, enemyMaxHP: 1000, enemyID: 1), damage: 40)
            let restored = try JSONDecoder().decode(OtomoBattle.self, from: JSONEncoder().encode(battle))
            precondition(restored == battle, "New companions must preserve saved battle state")
        }
        precondition(OtomoSkill(companionName: "未知のおとも") == nil)
        print("Seasonal companion integration: 26 client/server skills, costume inheritance, Unicode and battle persistence passed")
    }
}
