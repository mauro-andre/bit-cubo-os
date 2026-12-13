--!nonstrict
-- bitcubo/pwa — launcher_provider "apps": PWAs na busca do launcher.
-- include_in_global_search = true: PWAs aparecem na busca normal, sem prefixo.
-- Enter: foca a janela se o PWA já está rodando; senão lança via --app-id.

local function registry()
	return noctalia.state.get("registry") or {}
end

local function running()
	return noctalia.state.get("running") or {}
end

local function runningWindow(appid)
	for _, record in ipairs(running()) do
		if record.appid == appid then
			return record
		end
	end
	return nil
end

function onQuery(query)
	local text = noctalia.string.trim(query or "")
	local results = {}
	for _, app in ipairs(registry()) do
		local score = 0
		local matched = text == ""
		if not matched then
			local fuzzy = noctalia.fuzzyScore(text, app.name)
			if fuzzy then
				matched = true
				score = fuzzy
			end
		end
		if matched then
			local record = runningWindow(app.id)
			results[#results + 1] = {
				id = app.id,
				title = app.name,
				subtitle = if record then "PWA · rodando" else "PWA",
				icon = noctalia.appIconPath(app.desktop_id, 64) or app.icon
					or (if noctalia.isDarkMode()
						then "/usr/share/bit-cubo/assets/icon-branca.png"
						else "/usr/share/bit-cubo/assets/icon-teal.png"),
				score = score,
			}
		end
	end
	if #results == 0 then
		results[1] = {
			id = "",
			title = if text == "" then "Nenhum PWA instalado" else "Nenhum PWA encontrado",
			subtitle = "Instale pelo Chromium: menu → Salvar e compartilhar → Instalar página como app",
			glyph = "apps",
		}
	end
	launcher.setResults(query, results)
end

function onActivate(id)
	if id == "" then
		return
	end
	-- Já rodando: foca a janela existente (comportamento de app nativo).
	local record = runningWindow(id)
	if record then
		noctalia.umbriel.action({ action = "window-focus", window = record.window })
		return
	end
	-- Lança o PWA pelo argv do .desktop (chromium --app-id=<id>).
	for _, app in ipairs(registry()) do
		if app.id == id and type(app.argv) == "table" and #app.argv > 0 then
			noctalia.runAsync(app.argv)
			return
		end
	end
end