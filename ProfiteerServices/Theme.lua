-- Profiteer Services: every colour the window uses, and the small frame builders.
-- Same look as Pmail's dark theme (navy, old gold).

local _, ns = ...

ns.Theme = {
  background = { 0.06, 0.08, 0.12, 0.95 },
  edge = { 0.62, 0.5, 0.22, 1 },
  headerLeft = { 0.55, 0.42, 0.12, 0.55 },
  headerRight = { 0.55, 0.42, 0.12, 0 },
  title = { 1, 0.82, 0 },
  text = { 1, 1, 1 },
  muted = { 0.62, 0.66, 0.74 },
  accent = { 1, 0.82, 0 },
  rowAlt = { 1, 1, 1, 0.035 },
  rowHover = { 1, 0.82, 0, 0.1 },
  flash = { 1, 0.82, 0, 0.35 },
  outline = { 1, 0.2, 0.15, 1 },     -- around what the tutorial is explaining, and the tint over it
  outlineFill = { 1, 0.15, 0.1, 0.22 },
  blocked = { 0.03, 0.04, 0.06, 0.85 }, -- over the parts of the request it isn't about
  cardBack = { 0.06, 0.08, 0.12, 1 },
  inputBack = { 0.03, 0.04, 0.07, 1 },
  inputEdge = { 0.3, 0.35, 0.46, 1 },

  -- where the customer is
  here = { 0.25, 0.75, 0.25 },      -- your zone
  away = { 1, 0.6, 0.2 },           -- another zone
  unknown = { 0.6, 0.6, 0.6 },
  checking = { 0.6, 0.6, 0.6 },

  -- whether a customer has paid
  paid = { 0.35, 0.85, 0.35 },
  unpaid = { 1, 0.6, 0.2 },

  buttons = {
    default = { top = { 0.17, 0.21, 0.3 }, bottom = { 0.1, 0.12, 0.18 }, edge = { 0.36, 0.42, 0.55 },
                text = { 1, 1, 1 } },
    primary = { top = { 0.16, 0.45, 0.2 }, bottom = { 0.08, 0.26, 0.11 }, edge = { 0.35, 0.75, 0.4 },
                text = { 1, 1, 1 } },
    paid = { top = { 0.17, 0.21, 0.3 }, bottom = { 0.1, 0.12, 0.18 }, edge = { 0.36, 0.42, 0.55 },
             text = { 0.35, 0.85, 0.35 } },
    unpaid = { top = { 0.17, 0.21, 0.3 }, bottom = { 0.1, 0.12, 0.18 }, edge = { 0.36, 0.42, 0.55 },
               text = { 1, 0.6, 0.2 } },
    disabled = { top = { 0.14, 0.15, 0.17 }, bottom = { 0.09, 0.1, 0.11 }, edge = { 0.25, 0.27, 0.3 },
                 text = { 0.45, 0.47, 0.5 } },
  },
}
local T = ns.Theme

local UI = {}
ns.UI = UI

function UI.Text(parent, font, color)
  local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  if color then text:SetTextColor(unpack(T[color])) end
  return text
end

-- Money as text with coin icons.
function UI.Coins(copper)
  return GetMoneyString(copper, true)
end

-- Money in a list: gold, silver and copper each in their own column, so the coins line up between rows.
-- (x, y) is its top right corner. money:Set(nil) hides it.
local COLUMNS = { { "UI-CopperIcon", 0, 30 }, { "UI-SilverIcon", 30, 30 }, { "UI-GoldIcon", 60, 64 } }
function UI.Money(parent, x, y)
  local money, texts = {}, {}
  for i, column in ipairs(COLUMNS) do
    texts[i] = UI.Text(parent)
    texts[i]:SetJustifyH("RIGHT")
    texts[i]:SetWidth(column[3])
    texts[i]:SetPoint("TOPRIGHT", x - column[2], y)
  end
  function money:Set(copper)
    local c = copper or 0
    local gold, silver = math.floor(c / 10000), math.floor(c % 10000 / 100)
    local amounts = { copper and c % 100, c >= 100 and silver, c >= 10000 and BreakUpLargeNumbers(gold) }
    for i, column in ipairs(COLUMNS) do
      texts[i]:SetText(amounts[i] and ("%s|TInterface\\MoneyFrame\\%s:12:12:2:0|t"):format(amounts[i], column[1]) or "")
    end
  end
  function money:SetAlpha(alpha)
    for _, text in ipairs(texts) do text:SetAlpha(alpha) end
  end
  money.texts = texts
  return money
end

function UI.Gradient(texture, orientation, from, to)
  texture:SetColorTexture(1, 1, 1, 1)
  texture:SetGradient(orientation, CreateColor(from[1], from[2], from[3], from[4] or 1),
    CreateColor(to[1], to[2], to[3], to[4] or 1))
end

-- A flat shaded button. button:SetStyle("primary") changes its look.
function UI.Button(parent, width, height)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(width, height)
  local edge = button:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints()
  local back = button:CreateTexture(nil, "BORDER")
  back:SetPoint("TOPLEFT", 1, -1)
  back:SetPoint("BOTTOMRIGHT", -1, 1)
  local label = UI.Text(button)
  label:SetPoint("CENTER")
  local style, hovered = "default", false
  local function Look()
    local look = button:IsEnabled() and T.buttons[style] or T.buttons.disabled
    UI.Gradient(back, "VERTICAL", look.bottom, look.top)
    local lit = hovered and button:IsEnabled()
    edge:SetColorTexture(unpack(lit and T.accent or look.edge))
    label:SetTextColor(unpack(lit and T.accent or look.text))
  end
  function button:SetText(text) label:SetText(text) end
  function button:SetStyle(name) style = name; Look() end
  button:SetScript("OnEnter", function() hovered = true; Look() end)
  button:SetScript("OnLeave", function() hovered = false; Look() end)
  button:SetScript("OnHide", function() hovered = false end)
  button:SetScript("OnShow", Look)
  button:SetScript("OnEnable", Look)
  button:SetScript("OnDisable", Look)
  Look()
  return button
end

-- A clickable piece of text that underlines nothing and just brightens: button.label is the text.
function UI.TextButton(parent, font)
  local button = CreateFrame("Button", nil, parent)
  button:SetHeight(14)
  local label = UI.Text(button, font)
  label:SetPoint("LEFT")
  button.label = label
  -- sets the text and sizes the button to it, up to max wide
  function button:Fit(text, max)
    label:SetWidth(0)
    label:SetText(text)
    local width = math.min(math.ceil(label:GetStringWidth()) + 1, max)
    label:SetWidth(width)
    button:SetWidth(width)
  end
  button:SetScript("OnEnter", function() label:SetAlpha(0.75) end)
  button:SetScript("OnLeave", function() label:SetAlpha(1) end)
  return button
end

local BACKDROP = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }
UI.TITLE = 28

-- A dark window with a title bar and a close button, hidden to start with. window.band is the title bar's colour.
function UI.Window(parent, name, width, height, text)
  local window = CreateFrame("Frame", name, parent, "BackdropTemplate")
  window:Hide()
  window:SetSize(width, height)
  window:SetBackdrop(BACKDROP)
  window:SetBackdropColor(unpack(T.background))
  window:SetBackdropBorderColor(unpack(T.edge))
  local band = window:CreateTexture(nil, "BORDER")
  band:SetPoint("TOPLEFT", 1, -1)
  band:SetPoint("TOPRIGHT", -1, -1)
  band:SetHeight(UI.TITLE - 2)
  UI.Gradient(band, "HORIZONTAL", T.headerLeft, T.headerRight)
  local title = UI.Text(window, "GameFontNormal", "title")
  title:SetPoint("LEFT", band, "LEFT", 8, 0)
  title:SetText(text)
  local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 1, 1)
  close:SetScript("OnClick", function() window:Hide() end)
  window.close, window.title, window.band = close, title, band
  return window
end

-- A clickable red outline with a tint in it, to point at something.
local OUTLINE = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 }
function UI.Outline(parent)
  local outline = CreateFrame("Button", nil, parent, "BackdropTemplate")
  outline:SetBackdrop(OUTLINE)
  outline:SetBackdropColor(unpack(T.outlineFill))
  outline:SetBackdropBorderColor(unpack(T.outline))
  return outline
end

-- Puts a panel beside a window, on whichever side has room.
function UI.Beside(panel, window)
  panel:ClearAllPoints()
  local right, edge = window:GetRight(), UIParent:GetRight()
  if right and edge and right + panel:GetWidth() + 4 > edge then
    panel:SetPoint("TOPRIGHT", window, "TOPLEFT", -4, 0)
  else
    panel:SetPoint("TOPLEFT", window, "TOPRIGHT", 4, 0)
  end
end

-- A dark box with an edge, for a text box or a list.
function UI.Inset(parent)
  local inset = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  inset:SetBackdrop(BACKDROP)
  inset:SetBackdropColor(unpack(T.inputBack))
  inset:SetBackdropBorderColor(unpack(T.inputEdge))
  return inset
end

-- A text box over several lines (Enter finishes, it doesn't start a new line). box.holder is what you place.
function UI.EditBox(parent, width, height)
  local holder = UI.Inset(parent)
  holder:SetSize(width, height)
  holder:EnableMouse(true)
  local box = CreateFrame("EditBox", nil, holder)
  box:SetMultiLine(true)
  box:SetAutoFocus(false)
  box:SetFontObject(ChatFontNormal)
  box:SetPoint("TOPLEFT", 6, -5)
  box:SetPoint("TOPRIGHT", -6, -5)
  holder:SetScript("OnMouseDown", function() box:SetFocus() end) -- the box is only as tall as its text
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEditFocusGained", function() holder:SetBackdropBorderColor(unpack(T.accent)) end)
  box:SetScript("OnEditFocusLost", function() holder:SetBackdropBorderColor(unpack(T.inputEdge)) end)
  box.holder = holder
  return box
end

function UI.CheckBox(parent, text, tooltip)
  local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  check:SetSize(22, 22)
  local label = UI.Text(check)
  label:SetPoint("LEFT", check, "RIGHT", 2, 0)
  label:SetText(text)
  if tooltip then
    check:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(text, 1, 1, 1)
      GameTooltip:AddLine(tooltip, nil, nil, nil, true)
      GameTooltip:Show()
    end)
    check:SetScript("OnLeave", GameTooltip_Hide)
  end
  return check
end

-- Sets up a placed WowScrollBoxList with a scroll bar beside it. init(row, data) makes and fills a row.
function UI.ScrollList(parent, box, rowHeight, init)
  local scroll = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
  scroll:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, 0)
  scroll:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 0)
  if scroll.SetHideIfUnscrollable then scroll:SetHideIfUnscrollable(true) end
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(rowHeight)
  view:SetElementInitializer("Button", init)
  ScrollUtil.InitScrollBoxListWithScrollBar(box, scroll, view)
end
