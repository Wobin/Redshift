--[[
	Name: Redshift
	Author: Wobin
	URL: https://www.github.com/Wobin/Redshift
	Date: 10/12/2026
]]--

local mod = get_mod("Redshift")
mod.version = mod.get_metadata and mod:get_metadata("version") or "unknown"

local wave = mod:io_dofile("Redshift/scripts/mods/Redshift/modules/wave")

local asset_redirect = mod:io_dofile("Redshift/scripts/mods/Redshift/asset_redirect")
local REDIRECT_CONTRACT = "polychromatic_jet/live_hsv"
local REDIRECTS = {
	{ stock = "data/00/0028686adad0c743", file = "payload/0028686adad0c743.livehsv", sha256 = "f644c5b56e676192a904330c7a0fb5a2bd11ecc78634aef8d081e391454c5c29" },
	{ stock = "0f9a5678bd0a3560", file = "payload/0f9a5678bd0a3560.pyro", sha256 = "67689179e2acdff98f98d14f95a432e5cf13dd37bc050dc0c800eedbbd76f2ee" },
	{ stock = "76a1b3d86421bc64", file = "payload/76a1b3d86421bc64.pyro", sha256 = "439712978b30048125c10f68b8a9b76330faa63f47581f2aff825057b698e638" },
	{ stock = "data/94/943d1b280637fc01", file = "payload/943d1b280637fc01.livehsv", sha256 = "22a116c5a0ee0c13c45438b1cdc289dc1a9fec920369f1fae18f954e87fd8e5c" },
	{ stock = "5e2f514ce9a3a638", file = "payload/5e2f514ce9a3a638.pyro", sha256 = "b26533637ab3bebf2fc47c6ddca1da8ae065c32e3add7c5636fadd91d9393802" },
	{ stock = "4cc74ef319030258", file = "payload/4cc74ef319030258.pyro", sha256 = "65ebdb0cd44939f3c9a7fbd273e647a96fb6bfeffc5c9e42b83f9a2c1024e0ae" },
	{ stock = "cadc4aad69c172b6", file = "payload/cadc4aad69c172b6.pyro", sha256 = "80e10f44144ff9852e568506d29b2149725ca2dc2dea647eb6c055139beb32a7" },
	{ stock = "4a5ab95b41bb65a4", file = "payload/4a5ab95b41bb65a4.pyro", sha256 = "4a630da5848611129b9e65d02738340658ebd09574e147e91baeceff05c1459e" },
}
local _redirect_handles = {}
local _redirect_reported = {}
local _redirect_waiting = false

if asset_redirect then
	for i = 1, #REDIRECTS do
		local entry = REDIRECTS[i]

		_redirect_handles[i] = asset_redirect.register(mod, {
			stock = entry.stock,
			file = entry.file,
			sha256 = entry.sha256,
			priority = 0,
			contract = REDIRECT_CONTRACT,
		})
	end
end

local function report_redirects()
	local settled = true
	local restart = false

	for i = 1, #_redirect_handles do
		if not _redirect_reported[i] then
			local state = asset_redirect.state(_redirect_handles[i])

			if state == "pending" then
				settled = false
			else
				_redirect_reported[i] = true

				mod:info("redirect %s: %s", REDIRECTS[i].stock, state)

				restart = restart or state == "restart_required"
			end
		end
	end

	if restart then
		mod:echo(mod:localize("restart_required"))
	end

	return settled
end

local TEMPLATE_PATH = "scripts/settings/fx/effect_templates/renegade_sniper_laser"

-- ─────────────────────────────────────────────
-- Effect template wrap
-- ─────────────────────────────────────────────

local function get_template()
	local ok, template = pcall(require, TEMPLATE_PATH)
	if ok and type(template) == "table" and template.name == "renegade_sniper_laser" then
		return template
	end
	return nil
end

local function unwrap_template()
	local template = get_template()
	if not template then
		return
	end
	local orig = rawget(template, "__redshift_orig")
	if orig then
		if orig.start then
			template.start = orig.start
		end
		template.update, template.stop = orig.update, orig.stop
		template.__redshift_orig = nil
	end
end

local function wrap_template()
	local template = get_template()
	if not template then
		mod:error("Redshift: could not resolve the sniper laser effect template")
		return
	end
	unwrap_template()
	local orig = { update = template.update, stop = template.stop }
	template.__redshift_orig = orig

	template.update = function(template_data, template_context, dt, t)
		if mod:is_enabled() then
			wave.update(orig.update, template_data, template_context, dt, t)
		else
			orig.update(template_data, template_context, dt, t)
		end
	end
	template.stop = function(template_data, template_context)
		pcall(wave.on_laser_stop, template_data)
		orig.stop(template_data, template_context)
	end

	mod:info("Redshift: sniper laser template wrapped")
end

-- ─────────────────────────────────────────────
-- Spawn tint
-- ─────────────────────────────────────────────

mod:hook(World, "create_particles", function(func, world, effect_name, ...)
	local particle_id = func(world, effect_name, ...)
	if particle_id then
		wave.tint_spawn(world, effect_name, particle_id)
	end
	return particle_id
end)

-- ─────────────────────────────────────────────
-- Lifecycle
-- ─────────────────────────────────────────────

mod.on_all_mods_loaded = function()
	wrap_template()
	mod:info("Redshift " .. tostring(mod.version) .. " loaded")

	if not asset_redirect then
		return
	end

	asset_redirect.commit()

	_redirect_waiting = not report_redirects()
end

mod.update = function()
	if not _redirect_waiting then
		return
	end

	if asset_redirect.ready() then
		_redirect_waiting = false

		report_redirects()
	end
end

mod.on_unload = function()
	wave.teardown()
	unwrap_template()
end

mod.on_disabled = function()
	wave.teardown()
end

mod.on_game_state_changed = function(status, state_name)
	if status == "exit" and state_name == "StateGameplay" then
		wave.teardown()
	end
end

mod.on_setting_changed = function()
	wave.refresh_settings()
end


mod.on_settings_reset = function()
	mod.on_setting_changed()
end