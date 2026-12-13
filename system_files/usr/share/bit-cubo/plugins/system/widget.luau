--!nonstrict
-- bitcubo/system — widget "updates": badge quieto de update staged.
-- Lê `bootc status --json` (local, barato) a cada 60s; staged != nil = badge.
-- Click abre o panel de gestão. Sem staged, o widget não ocupa a bar.

local snapshot = { staged = false, version = "?" }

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

function render()
	-- Sempre visível na zona da tray: glyph de estado, click abre o panel.
	barWidget.setVisible(true)
	if snapshot.staged == true then
		barWidget.render(ui.row({
			gap = 6,
			align = "center",
			paddingH = 8,
			radius = 8,
			fill = "primary/0.30",
			tooltip = "Update pronto: " .. tostring(snapshot.stagedVersion or "?") .. " · click pra gerenciar",
			onClick = function()
				noctalia.togglePanel("bitcubo/system:panel")
			end,
		}, {
			ui.glyph({ name = "refresh", size = 14, color = "primary" }),
			ui.label({ text = "update", fontSize = 12, color = "primary" }),
		}))
	else
		barWidget.render(ui.row({
			align = "center",
			paddingH = 6,
			radius = 8,
			tooltip = "Sistema em dia · click pra gerenciar atualizações",
			onClick = function()
				noctalia.togglePanel("bitcubo/system:panel")
			end,
		}, {
			ui.glyph({ name = "shield-check", size = 14, color = "on_surface_variant" }),
		}))
	end
end

noctalia.state.watch("bitcubo-system", function(value)
	if type(value) == "table" then
		snapshot = value
		render()
	end
end)

function update()
	noctalia.setUpdateInterval(60000)
	refresh()
end

function onExit()
	barWidget.setVisible(false)
end

render()