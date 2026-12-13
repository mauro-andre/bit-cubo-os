--!nonstrict
-- bitcubo/pwa — service "registry": a ponte PWA-first.
--
-- Duas fontes:
--   1. PWAs instalados: ~/.local/share/applications/chrome-<appid>-<profile>.desktop
--      (gerados pelo Chromium ao instalar um site como app).
--   2. PWAs rodando: janelas do compositor via noctalia.compositor.subscribe,
--      casando app_id "chrome-<appid>-<profile>" com o registry.
--
-- Publica em noctalia.state (compartilhado entre entries do plugin):
--   "registry" -> array de apps instalados
--   "running"  -> array de janelas PWA abertas

local SCAN_EVERY_TICKS = 5 -- re-escaneia .desktop a cada 5s (instalação/remoção de PWAs)

local home = noctalia.getenv("HOME") or ""
local appDir = home .. "/.local/share/applications"

-- Lê um .desktop e retorna o grupo [Desktop Entry] como tabela chave=valor.
local function parseDesktop(path)
	local content = noctalia.readFile(path)
	if type(content) ~= "string" then
		return nil
	end
	local entry = {}
	local inEntry = false
	for line in string.gmatch(content, "[^\r\n]+") do
		if line == "[Desktop Entry]" then
			inEntry = true
		elseif string.sub(line, 1, 1) == "[" then
			inEntry = false
		elseif inEntry then
			local key, value = string.match(line, "^([%w%-]+)=(.*)$")
			if key and entry[key] == nil then
				entry[key] = value
			end
		end
	end
	return entry
end

-- Exec do .desktop -> argv (remove field codes %u/%U/%f/etc).
local function execArgv(exec)
	local argv = {}
	for token in string.gmatch(exec, "%S+") do
		if not string.match(token, "^%%") then
			argv[#argv + 1] = token
		end
	end
	return argv
end

local function scan()
	local registry = {}
	local names = noctalia.listDir(appDir)
	if type(names) == "table" then
		for _, name in ipairs(names) do
			-- chrome-<id>-<profile>.desktop: id hex (PWA instalado) ou derivado da URL (--app)
			local appid, profile = string.match(name, "^chrome%-(.-)%-(%w+)%.desktop$")
			if appid then
				local entry = parseDesktop(appDir .. "/" .. name)
				if entry and entry.Name and entry.Exec then
					registry[#registry + 1] = {
						id = appid,
						name = entry.Name,
						desktop_id = string.sub(name, 1, #name - #".desktop"),
						wm_class = entry.StartupWMClass or ("chrome-" .. appid .. "-" .. profile),
						argv = execArgv(entry.Exec),
						icon = entry.Icon,
					}
				end
			end
		end
	end
	table.sort(registry, function(a, b)
		return string.lower(a.name) < string.lower(b.name)
	end)
	noctalia.state.set("registry", registry)
end

-- Janelas PWA rodando: snapshot completo do compositor a cada evento "windows".
-- Layout ativo: evento "workspaces" → estado "layout" + OSD do shell no change.
local LAYOUT_GLYPH = {
	stacking = "stack-2",
	scrolling = "columns-3",
	dwindle = "binary-tree",
	master = "layout-sidebar",
}

local lastLayout = nil

local function onWorkspaces(data)
	local active = nil
	for _, ws in ipairs(data) do
		if type(ws) == "table" and ws.active == true then
			active = ws
			break
		end
	end
	if active == nil or type(active.layout) ~= "string" then
		return
	end
	local changed = lastLayout ~= nil and lastLayout ~= active.layout
	lastLayout = active.layout
	noctalia.state.set("layout", { mode = active.layout, workspace = active.name or tostring(active.index or "") })
	if changed then
		pcall(noctalia.osd.show, LAYOUT_GLYPH[active.layout] or "layout-2", active.layout)
	end
end

local function onCompositorEvent(event, data)
	if event == "windows" and type(data) == "table" then
		local running = {}
		for _, window in ipairs(data) do
			if type(window) == "table" and type(window.app_id) == "string" then
				local appid = string.match(window.app_id, "^chrome%-(.-)%-(%w+)$")
				if appid then
					running[#running + 1] = {
						appid = appid,
						window = window.id,
						title = window.title or "",
						focused = window.focused == true,
						workspace = window.workspace,
					}
				end
			end
		end
		noctalia.state.set("running", running)
	elseif event == "workspaces" and type(data) == "table" then
		onWorkspaces(data)
	elseif event == "reset" or event == "error" then
		noctalia.state.set("running", {})
		lastLayout = nil
	end
end

local subscription = nil

local function subscribe()
	if subscription ~= nil then
		return
	end
	if type(noctalia.compositor) ~= "table" or type(noctalia.compositor.subscribe) ~= "function" then
		return
	end
	local ok, id = pcall(noctalia.compositor.subscribe, { events = { "windows", "workspaces" } }, onCompositorEvent)
	if ok and type(id) == "number" then
		subscription = id
	end
end

-- Load: escaneia já e assina o compositor (padrão unified-taskbar).
scan()
subscribe()

noctalia.setUpdateInterval(1000)
local ticks = 0

function update()
	ticks += 1
	if ticks % SCAN_EVERY_TICKS == 0 then
		scan()
	end
	if subscription == nil then
		subscribe()
	end
end

function onExit()
	if subscription ~= nil then
		pcall(noctalia.compositor.unsubscribe, subscription)
		subscription = nil
	end
end