-- The entry for data broker bars, such as EllesmereUI DataBars
local addonName, ns = ...

function ns.CreateBroker()
	LibStub("LibDataBroker-1.1"):NewDataObject(addonName, {
		type = "launcher",
		label = "MarketKeeper",
		icon = "Interface\\AddOns\\" .. addonName .. "\\icon.tga",
		OnClick = ns.LauncherClick,
		OnTooltipShow = function(tooltip)
			tooltip:AddLine("MarketKeeper", 1, 1, 1)
			ns.AddLauncherTooltip(tooltip)
		end,
	})
end
