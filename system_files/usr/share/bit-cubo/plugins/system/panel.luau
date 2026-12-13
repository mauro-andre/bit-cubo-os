--!nonstrict
-- bitcubo/system — panel "updates": gestão de atualizações do sistema.
-- Motor = uupd (bootc stage + flatpak + fwupd notify); aqui a cara da casa:
-- versão bootada/staged, verificar (bootc upgrade --check), atualizar (uupd
-- via pkexec/polkit wheel), reiniciar pra aplicar (session menu do Noctalia).

local snapshot = { staged = false, version = "?" }
local checkText = nil
local busy = nil

local function refresh()
	noctalia.runAsync({ "bootc", "status", "--json" }, function(result)
		if type(result) == "table" and result.exitCode == 0 and type(result.out) == "string" then
			local ok, doc = pcall(noctalia.json.decode, result.out)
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
	noctalia.runAsync({ "bootc", "upgrade", "--check" }, function(result)
		busy = nil
		local out = type(result) == "table" and (result.out or result.err) or nil
		checkText = tail(out, 400) or "sem resposta do bootc"
		render()
	end)
end

local function onUpdate()
	busy = "Atualizando (uupd)…"
	checkText = nil
	render()
	noctalia.runAsync({ "pkexec", "uupd" }, function(result)
		busy = nil
		local out = type(result) == "table" and (result.out or result.err) or nil
		checkText = tail(out, 400)
		refresh()
	end)
end

local function onReboot()
	noctalia.runAsync({ "noctalia", "msg", "session", "reboot" })
end

function render()
	local children = {
		ui.row({ align = "center", gap = 8 }, {
			ui.glyph({ name = "refresh", size = 20, color = "primary" }),
			ui.label({ text = "Atualizações", fontSize = 16, fontWeight = "bold", flexGrow = 1 }),
			ui.button({ glyph = "close", variant = "ghost", onClick = function() panel.close() end }),
		}),
		ui.column({ gap = 4, padding = 10, radius = 10, fill = "on_surface/0.06" }, {
			ui.label({ text = "Sistema no ar", color = "on_surface_variant", fontSize = 11 }),
			ui.label({ text = tostring(snapshot.version), fontSize = 13 }),
		}),
	}

	if snapshot.staged == true then
		children[#children + 1] = ui.column({ gap = 4, padding = 10, radius = 10, fill = "primary/0.15" }, {
			ui.label({ text = "Update pronto pra aplicar", color = "primary", fontSize = 11 }),
			ui.label({ text = tostring(snapshot.stagedVersion or "?"), fontSize = 13 }),
			ui.label({ text = "Reinicie pra entrar na nova imagem.", color = "on_surface_variant", fontSize = 11 }),
		})
	else
		children[#children + 1] = ui.label({
			text = "Nenhum update staged. O timer do uupd verifica em background.",
			color = "on_surface_variant",
			fontSize = 11,
		})
	end

	if busy ~= nil then
		children[#children + 1] = ui.label({ text = busy, color = "primary", fontSize = 12 })
	end
	if checkText ~= nil and checkText ~= "" then
		children[#children + 1] = ui.label({ text = checkText, color = "on_surface_variant", fontSize = 11, maxWidth = 340, maxLines = 8 })
	end

	children[#children + 1] = ui.separator({})
	children[#children + 1] = ui.row({ gap = 6 }, {
		ui.button({ text = "Verificar", glyph = "search", flexGrow = 1, enabled = busy == nil, onClick = onVerify }),
		ui.button({ text = "Atualizar", glyph = "download", variant = "primary", flexGrow = 1, enabled = busy == nil, onClick = onUpdate }),
	})
	children[#children + 1] = ui.button({
		text = "Reiniciar pra aplicar",
		glyph = "restart",
		variant = "secondary",
		enabled = snapshot.staged == true and busy == nil,
		onClick = onReboot,
	})
	children[#children + 1] = ui.label({
		text = "Flatpaks e firmware: o uupd cuida junto (fwupd só notifica).",
		color = "on_surface_variant",
		fontSize = 10,
	})

	panel.render(ui.column({ flexGrow = 1, gap = 8, padding = 10 }, children))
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