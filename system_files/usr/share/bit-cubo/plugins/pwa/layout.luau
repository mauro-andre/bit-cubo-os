--!nonstrict
-- bitcubo/pwa — widget "layout": modo de layout do workspace ativo na bar.
-- Feedback persistente do Umbriel (stacking/scrolling/dwindle/master); o service
-- publica "layout" a cada evento workspaces e dispara o OSD do shell na mudança.

local GLYPH = {
	stacking = "stack-2",
	scrolling = "columns-3",
	dwindle = "binary-tree",
	master = "layout-sidebar",
}

local function render()
	local layout = noctalia.state.get("layout")
	if type(layout) ~= "table" or type(layout.mode) ~= "string" then
		barWidget.setVisible(false)
		return
	end
	barWidget.setVisible(true)
	barWidget.render(ui.row({
		gap = 6,
		align = "center",
		paddingH = 8,
		radius = 8,
		fill = "on_surface/0.08",
		tooltip = "Layout do workspace " .. (layout.workspace or "") .. " · Super+Ctrl+L cicla",
	}, {
		ui.glyph({ name = GLYPH[layout.mode] or "layout-2", size = 14 }),
		ui.label({ text = layout.mode, fontSize = 12 }),
	}))
end

noctalia.state.watch("layout", function()
	render()
end)

function update()
	noctalia.setUpdateInterval(1000)
	render()
end

function onExit()
	barWidget.setVisible(false)
end