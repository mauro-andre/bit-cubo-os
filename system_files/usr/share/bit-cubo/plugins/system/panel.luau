--!nonstrict
-- bitcubo/system — panel "updates": gestão de atualizações, cara da casa.
-- Motor = uupd (bootc stage + flatpak + fwupd notify); aqui só a integração:
-- cards quietos, chip de versão, cubo da marca, logs em mono, ações claras.

local snapshot = { staged = false, version = "?" }
local checkText = nil
local busy = nil

local function refresh()
	noctalia.runAsync({ "pkexec", "bootc", "status", "--json" }, function(result)
		if type(result) == "table" and result.exitCode == 0 and type(result.stdout) == "string" then
			local ok, doc = pcall(noctalia.json.decode, result.stdout)
			if ok and type(doc) == "table" and type(doc.status) == "table" then
				local booted = doc.status.booted
				local image = type(booted) == "table" and booted.image or nil
				local staged = doc.status.staged
				local stagedImage = type(staged) == "table" and staged.image or nil
				snapshot = {
					staged = stagedImage ~= nil,
					version = type(image) == "table" and (image.version or image.digest) or "?",
					stagedVersion = stagedImage ~= nil and (stagedImage.version or stagedImage.digest) or nil,
				}
				noctalia.state.set("bitcubo-system", snapshot)
			end
		end
		render()
	end)
end

local function tail(text, n)
	if type(text) ~= "string" then
		return nil
	end
	text = text:gsub("%s+$", "")
	if #text > n then
		text = "…" .. text:sub(#text - n + 1)
	end
	return text
end

local function onVerify()
	busy = "Verificando…"
	checkText = nil
	render()
	noctalia.runAsync({ "pkexec", "bootc", "upgrade", "--check" }, function(result)
		busy = nil
		local out = type(result) == "table" and (result.stdout or result.stderr) or nil
		checkText = tail(out, 600) or "sem resposta do bootc"
		render()
	end)
end

local function onUpdate()
	busy = "Atualizando…"
	checkText = nil
	render()
	noctalia.runAsync({ "pkexec", "uupd" }, function(result)
		busy = nil
		local out = type(result) == "table" and (result.stdout or result.stderr) or nil
		checkText = tail(out, 600)
		refresh()
	end)
end

local function onReboot()
	noctalia.runAsync({ "noctalia", "msg", "session", "reboot" })
end

local function card(children, fill)
	return ui.column({ gap = 6, padding = 12, radius = 12, fill = fill or "on_surface/0.06" }, children)
end

local function chip(text, color)
	return ui.column({ paddingH = 8, paddingV = 3, radius = 8, fill = (color or "primary") .. "/0.15" }, {
		ui.label({ text = text, fontSize = 11, color = color or "primary" }),
	})
end

function render()
	local cube = noctalia.isDarkMode()
		and "/usr/share/bit-cubo/assets/icon-branca.png"
		or "/usr/share/bit-cubo/assets/icon-teal.png"

	local statusGlyph = snapshot.staged == true and "refresh" or "shield-check"
	local statusText = snapshot.staged == true and "Update pronto pra aplicar" or "Sistema em dia"
	local statusColor = snapshot.staged == true and "primary" or "on_surface_variant"

	local children = {
		-- Header: cubo da marca + título + fechar
		ui.row({ align = "center", gap = 10 }, {
			ui.image({ path = cube, width = 22, height = 22, fit = "contain" }),
			ui.label({ text = "Atualizações", fontSize = 16, fontWeight = "bold", flexGrow = 1 }),
			ui.button({ glyph = "close", variant = "ghost", onClick = function() panel.close() end }),
		}),

		-- Card do sistema no ar: nome + chip de versão + status
		card({
			ui.row({ align = "center", gap = 8 }, {
				ui.label({ text = "Bit Cubo OS", fontSize = 13, fontWeight = "bold", flexGrow = 1 }),
				chip(tostring(snapshot.version)),
			}),
			ui.row({ align = "center", gap = 6 }, {
				ui.glyph({ name = statusGlyph, size = 14, color = statusColor }),
				ui.label({ text = statusText, fontSize = 12, color = statusColor }),
			}),
			snapshot.staged == true and ui.label({
				text = "Nova imagem: " .. tostring(snapshot.stagedVersion or "?") .. " · reinicie pra entrar nela",
				fontSize = 11,
				color = "on_surface_variant",
			}) or ui.label({
				text = "O timer do uupd verifica em background (bootc + flatpak).",
				fontSize = 11,
				color = "on_surface_variant",
			}),
		}),
	}

	-- Estado de trabalho / log do último comando
	if busy ~= nil then
		children[#children + 1] = card({
			ui.row({ align = "center", gap = 8 }, {
				ui.glyph({ name = "loader-2", size = 14, color = "primary" }),
				ui.label({ text = busy, fontSize = 12, color = "primary" }),
			}),
		}, "primary/0.10")
	end
	if checkText ~= nil and checkText ~= "" then
		children[#children + 1] = card({
			ui.scroll({ height = 110, gap = 4 }, {
				ui.label({
					text = checkText,
					fontSize = 11,
					fontFamily = "JetBrains Mono",
					color = "on_surface_variant",
					maxWidth = 320,
					maxLines = 30,
				}),
			}),
		}, "on_surface/0.04")
	end

	-- Ações: primária cheia, secundárias lado a lado
	children[#children + 1] = ui.button({
		text = "Atualizar agora",
		glyph = "download",
		variant = "primary",
		enabled = busy == nil,
		onClick = onUpdate,
	})
	children[#children + 1] = ui.row({ gap = 6 }, {
		ui.button({ text = "Verificar", glyph = "search", flexGrow = 1, enabled = busy == nil, onClick = onVerify }),
		ui.button({
			text = "Reiniciar",
			glyph = "restart",
			variant = "secondary",
			flexGrow = 1,
			enabled = snapshot.staged == true and busy == nil,
			onClick = onReboot,
		}),
	})
	children[#children + 1] = ui.spacer({ flexGrow = 1 })
	children[#children + 1] = ui.label({
		text = "uupd cuida de bootc + flatpak · fwupd só notifica firmware",
		fontSize = 10,
		color = "on_surface_variant",
	})

	panel.render(ui.column({ flexGrow = 1, gap = 10, padding = 12 }, children))
end

function onOpen(_context)
	snapshot = noctalia.state.get("bitcubo-system") or snapshot
	render()
	refresh()
end

noctalia.state.watch("bitcubo-system", function(value)
	if type(value) == "table" then
		snapshot = value
		render()
	end
end)