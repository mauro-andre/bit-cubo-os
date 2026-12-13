--!nonstrict
-- bitcubo/pwa — widget "taskbar": PWAs rodando na bar.
-- Ícone real do app (appIconPath resolve o .desktop do PWA), click = focus.
-- Quiet by design: o widget se esconde quando nenhum PWA está rodando.

local iconCache = {}

local function desktopIdFor(appid)
	for _, app in ipairs(noctalia.state.get("registry") or {}) do
		if app.id == appid then
			return app.desktop_id
		end
	end
	return nil
end

local function iconFor(appid)
	local cached = iconCache[appid]
	if cached then
		return cached
	end
	local target = desktopIdFor(appid) or ("chrome-" .. appid .. "-Default")
	local path = noctalia.appIconPath(target, 20)
	-- Só cacheia sucesso: miss antes do registry existir não pode virar permanente.
	if path then
		iconCache[appid] = path
	end
	return path
end

local function render()
	local running = noctalia.state.get("running") or {}
	if #running == 0 then
		barWidget.setVisible(false)
		return
	end
	barWidget.setVisible(true)

	local children = {}
	for _, record in ipairs(running) do
		local path = iconFor(record.appid)
		-- Fallback da marca: cubo branco no dark, teal no light (contraste nos dois).
		local icon = if path
			then ui.image({ key = "icon", path = path, width = 20, height = 20, fit = "contain" })
			else ui.image({
				key = "icon",
				path = if noctalia.isDarkMode()
					then "/usr/share/bit-cubo/assets/icon-branca.png"
					else "/usr/share/bit-cubo/assets/icon-teal.png",
				width = 20,
				height = 20,
				fit = "contain",
			})
		local windowId = record.window
		children[#children + 1] = ui.row({
			key = "pwa:" .. tostring(windowId),
			width = 32,
			height = 28,
			align = "center",
			radius = 8,
			fill = if record.focused then "primary/0.30" else "on_surface/0.08",
			onClick = function()
				noctalia.umbriel.action({ action = "window-focus", window = windowId })
			end,
		}, { icon })
	end
	barWidget.render(ui.row({ gap = 4, align = "center" }, children))
end

-- Atualização viva: o service publica "running"/"registry" e o widget re-renderiza.
noctalia.state.watch("running", function()
	render()
end)
noctalia.state.watch("registry", function()
	render()
end)

function update()
	noctalia.setUpdateInterval(1000)
	render()
end

function onExit()
	barWidget.setVisible(false)
end