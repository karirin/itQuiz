const assert = require("node:assert/strict");
const test = require("node:test");
const aliases = require("../seasonal-companion-skills.json");
const companions = new Set(require("../ranked-league-companions.json"));
const {startSkill, resolveSkillTurn, useChargedSkill} = require("../ranked-league-skills");

function comparable(value) {
  return JSON.parse(JSON.stringify(value, (key, item) => key === "id" ? "activation-id" : item));
}

test("all 26 seasonal companions are recognized and inherit working league skills", () => {
  assert.equal(Object.keys(aliases).length, 26);
  for (const [name, template] of Object.entries(aliases)) {
    assert(companions.has(name), name);
    assert(companions.has(template), template);
    const makeBattle = (avatar) => ({player: {maxHP: 1000, attack: 40},
      opponent: {maxHP: 10000, attack: 50}, playerHP: 1000, opponentHP: 10000,
      skill: startSkill(avatar, 1000)});
    const seasonal = makeBattle(name);
    const original = makeBattle(template);
    assert(seasonal.skill, name);
    assert.equal(seasonal.skill.skill, template);
    for (let index = 0; index < 20; index++) {
      for (const battle of [seasonal, original]) {
        Object.assign(battle, resolveSkillTurn(battle, index % 5 !== 2));
        const charged = useChargedSkill(battle);
        if (charged) Object.assign(battle, charged);
      }
      assert.deepEqual(comparable(seasonal), comparable(original), name);
    }
  }
});
