describe("TestAftershock", function()
	before_each(function()
		newBuild()
	end)

	teardown(function()
		-- newBuild() takes care of resetting everything in setup()
	end)

	local function setupSkill(weaponBase, gemLine, customMods)
		if weaponBase then
			build.itemsTab:CreateDisplayItemFromRaw("New Item\n" .. weaponBase)
			build.itemsTab:AddDisplayItem()
		end
		build.skillsTab:PasteSocketGroup(gemLine)
		build.mainSocketGroup = 1
		build.configTab.input.customMods = customMods or ""
		build.configTab:BuildModList()
		runCallback("OnFrame")
		return build.calcsTab.mainOutput
	end

	local function assertClose(expected, actual)
		assert.is_true(math.abs(expected - actual) < 0.001, string.format("expected %s, got %s", tostring(expected), tostring(actual)))
	end

	it("Earthbreaker gives slam skills a chance to cause an additional aftershock, scaling DPS but not average hit", function()
		local base = setupSkill("Wooden Club", "Leap Slam 20/0  1")
		local baseDPS, baseAvg = base.TotalDPS, base.AverageDamage
		assert.is_true(baseDPS > 0)
		assert.are.equals(0, base.AftershockChance)

		newBuild()
		local out = setupSkill("Wooden Club", "Leap Slam 20/0  1", "25% chance for Slam Skills you use yourself to cause an additional Aftershock")
		assert.are.equals(25, out.AftershockChance)
		assertClose(baseDPS * 1.25, out.TotalDPS)
		assertClose(baseAvg, out.AverageDamage)
	end)

	it("does not give non-slam skills an aftershock chance", function()
		local out = setupSkill("Wooden Club", "Perfect Strike 20/0  1", "25% chance for Slam Skills you use yourself to cause an additional Aftershock")
		assert.is_true(out.TotalDPS > 0)
		assert.is_nil(out.AftershockChance)
	end)

	it("stacks aftershock chance from passives and support gems without a cap", function()
		local base = setupSkill("Wooden Club", "Leap Slam 20/0  1")
		local baseDPS = base.TotalDPS

		newBuild()
		local out = setupSkill("Wooden Club", "Leap Slam 20/0  1", [[
		25% chance for Slam Skills you use yourself to cause an additional Aftershock
		10% chance for Mace Slam Skills you use yourself to cause an additional Aftershock
		5% chance for Slam Skills to cause an additional Aftershock
		]])
		assert.are.equals(40, out.AftershockChance)

		newBuild()
		out = setupSkill("Wooden Club", "Leap Slam 20/0  1\nAftershock II 20/0  1", "80% chance for Slam Skills you use yourself to cause an additional Aftershock")
		assert.are.equals(115, out.AftershockChance)
		assertClose(baseDPS * 2.15, out.TotalDPS)
	end)

	it("only applies mace slam aftershock chance when attacking with a mace", function()
		local out = setupSkill("Hardwood Spear", "Thunderous Leap 20/0  1", "10% chance for Mace Slam Skills you use yourself to cause an additional Aftershock")
		assert.is_true(out.TotalDPS > 0)
		assert.are.equals(0, out.AftershockChance)

		newBuild()
		out = setupSkill("Hardwood Spear", "Thunderous Leap 20/0  1", "25% chance for Slam Skills you use yourself to cause an additional Aftershock")
		assert.are.equals(25, out.AftershockChance)

		newBuild()
		out = setupSkill("Wooden Club", "Leap Slam 20/0  1", "10% chance for Mace Slam Skills you use yourself to cause an additional Aftershock")
		assert.are.equals(10, out.AftershockChance)
	end)

	it("only applies shapeshift slam aftershock chance to shapeshift slams", function()
		local out = setupSkill("Changeling Talisman", "Rampage 20/0  1", "15% chance for Shapeshift Slam Skills you use yourself to cause an additional Aftershock")
		assert.is_true(out.TotalDPS > 0)
		assert.are.equals(15, out.AftershockChance)

		newBuild()
		out = setupSkill("Wooden Club", "Leap Slam 20/0  1", "15% chance for Shapeshift Slam Skills you use yourself to cause an additional Aftershock")
		assert.are.equals(0, out.AftershockChance)
	end)

	describe("Seismic Cry", function()
		-- Sets up the main skill first so it stays socket group 1, then adds Seismic Cry in its own group
		local function setupWithSeismic(mainGemLine, seismicGemLine, warcryMode, customMods)
			build.configTab.input.warcryMode = warcryMode
			setupSkill("Wooden Club", mainGemLine, customMods)
			if seismicGemLine then
				build.skillsTab:PasteSocketGroup(seismicGemLine)
			end
			build.buildFlag = true
			runCallback("OnFrame")
			return build.calcsTab.mainOutput
		end

		it("Empowers Slams to perform an additional Aftershock, scaling DPS but not average hit", function()
			local base = setupWithSeismic("Leap Slam 20/0  1", nil, "MAX")

			newBuild()
			local out = setupWithSeismic("Leap Slam 20/0  1", "Seismic Cry 20/0  1", "MAX")
			assert.are.equals(1, out.SeismicAdditionalAftershocks)
			assertClose(2, out.AftershockEffect)
			assertClose(base.TotalDPS * 2, out.TotalDPS)
			assertClose(base.AverageDamage, out.AverageDamage)
		end)

		it("makes Aftershocks of Empowered Slams deal 0.5% more damage per 1% quality", function()
			local out = setupWithSeismic("Leap Slam 20/0  1", "Seismic Cry 20/20  1", "MAX")
			assertClose(1.10, out.SeismicAftershockDamageMultiplier)
			assertClose(2.10, out.AftershockEffect)
		end)

		it("counts quality from Paragon towards the more Aftershock damage", function()
			build.itemsTab:CreateDisplayItemFromRaw("Rarity: RARE\nParagon Amulet\nGold Amulet\nImplicits: 0\nAllocates Paragon")
			build.itemsTab:AddDisplayItem()
			local out = setupWithSeismic("Leap Slam 20/0  1", "Seismic Cry 20/20  1", "MAX")
			assert.is_not_nil(build.calcsTab.mainEnv.allocNodes[20686])
			-- 25 quality gives 12.5, and the integer stat value rounds down to 12
			assertClose(1.12, out.SeismicAftershockDamageMultiplier)
			assertClose(2.12, out.AftershockEffect)
		end)

		it("applies the more damage to the Slam's own chance-based Aftershocks while Empowered", function()
			local out = setupWithSeismic("Leap Slam 20/0  1", "Seismic Cry 20/20  1", "MAX", "25% chance for Slam Skills you use yourself to cause an additional Aftershock")
			assert.are.equals(25, out.AftershockChance)
			assertClose(1 + 1.25 * 1.10, out.AftershockEffect)
		end)

		it("averages the Empowered Aftershock by the share of Empowered Slams", function()
			local out = setupWithSeismic("Leap Slam 20/0  1", "Seismic Cry 20/20  1", "AVERAGE")
			assert.is_true(out.SeismicEmpoweredCount > 0)
			assert.is_true(out.SeismicUpTimeRatio > 0 and out.SeismicUpTimeRatio < 100)
			assertClose(1 + 1.10 * out.SeismicUpTimeRatio / 100, out.AftershockEffect)
		end)

		it("counts towards the uptime of Empowered Attack damage", function()
			build.configTab.input.conditionEmpowered = true
			local out = setupWithSeismic("Leap Slam 20/0  1", "Seismic Cry 20/20  1", "AVERAGE", "Empowered Attacks deal 30% increased Damage")
			assert.is_true(out.SeismicUpTimeRatio > 0)
			assertClose(out.SeismicUpTimeRatio, out.ExertedAttackUptimeRatio)
			local scaledIncrease
			for _, mod in ipairs(build.calcsTab.mainEnv.player.mainSkill.skillModList) do
				if mod.source == "Uptime Scaled Empowered Attacks" then
					scaledIncrease = mod.value
				end
			end
			assertClose(30 * out.SeismicUpTimeRatio / 100, scaledIncrease)
		end)

		it("does not affect skills that are not Slams", function()
			local base = setupWithSeismic("Perfect Strike 20/0  1", nil, "MAX")

			newBuild()
			local out = setupWithSeismic("Perfect Strike 20/0  1", "Seismic Cry 20/20  1", "MAX")
			assert.is_true(out.TotalDPS > 0)
			assertClose(base.TotalDPS, out.TotalDPS)
			assert.is_nil(out.SeismicUpTimeRatio)
		end)
	end)
end)
