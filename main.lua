local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Event = require("ui/event")
local Font = require("ui/font")
local FontList = require("fontlist")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local IconWidget = require("ui/widget/iconwidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local InputDialog = require("ui/widget/inputdialog")
local LineWidget = require("ui/widget/linewidget")
local NetworkMgr = require("ui/network/manager")
local Notification = require("ui/widget/notification")
local ScrollHtmlWidget = require("ui/widget/scrollhtmlwidget")
local Size = require("ui/size")
local SpinWidget = require("ui/widget/spinwidget")
local TextWidget = require("ui/widget/textwidget")
local Translator = require("ui/translator")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local T = require("ffi/util").template
local util = require("util")
local _ = require("gettext")

local Screen = Device.screen

local CFG = {
    ENABLED = "floatingtranslate_enabled",
    STYLE = "floatingtranslate_popup_style",
    POSITION = "floatingtranslate_popup_position",
    CARD_HEIGHT = "floatingtranslate_card_height_ratio",
    FONT_SIZE = "floatingtranslate_popup_font_size",
    FONT_FAMILY = "floatingtranslate_font_family",
    BORDER_THICKNESS = "floatingtranslate_border_thickness",
    BORDER_DARKNESS = "floatingtranslate_border_darkness",
    SHOW_HEADER = "floatingtranslate_show_header",
    VISIBLE_ACTIONS = "floatingtranslate_visible_actions",
    ACTIONS_ORDER = "floatingtranslate_actions_order",
    CUSTOM_LABELS = "floatingtranslate_action_custom_labels",
    CUSTOM_ICONS = "floatingtranslate_action_custom_icons",
    ENGINE = "floatingtranslate_engine",
    DEEPL_KEY = "floatingtranslate_deepl_key",
    GEMINI_KEY = "floatingtranslate_gemini_key",
    TARGET_LANG = "floatingtranslate_target_lang",
}

local UI_FONT_SIZE = 20
local FONT_SIZES = { 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 34, 38 }
local FONT_FACE_ALIAS = "FloatingTranslateFace"
local MIN_CONTENT_WIDTH = Screen:scaleBySize(120)
local KOREADER_ICON_SIZE = Screen:scaleBySize(24)

local STYLE_CLASSIC = "classic"
local STYLE_KOBO = "kobo"
local STYLE_KINDLE = "kindle"
local POS_NEAR_WORD = "near_word"
local POS_SCREEN_EDGE = "screen_edge"

local ENGINE_GOOGLE = "google"
local ENGINE_DEEPL = "deepl"
local ENGINE_GEMINI = "gemini"

local ACTIONS = {
    { id = "highlight", label = _("Highlight"), short_label = _("Highlight") },
    { id = "copy", label = _("Copy"), short_label = _("Copy") },
    { id = "search_book", label = _("Fulltext search"), short_label = _("Search") },
    { id = "wikipedia", label = _("Wikipedia"), short_label = _("Wiki") },
    { id = "vocabulary", label = _("Save for review"), short_label = _("Save") },
}

local ACTION_BY_ID = {}
for _, a in ipairs(ACTIONS) do
    ACTION_BY_ID[a.id] = a
end

local STYLE_LAYOUT = {
    [STYLE_CLASSIC] = {
        panel_padding_top = Screen:scaleBySize(10),
        panel_padding_bottom = Screen:scaleBySize(6),
        text_button_gap = Screen:scaleBySize(6),
        button_row_separator_width = math.max(1, Screen:scaleBySize(1.5)),
        content_padding_left = Screen:scaleBySize(18),
        content_padding_right = Screen:scaleBySize(14),
        card_outer_side_margin = Screen:scaleBySize(10),
        card_outer_bottom_margin = Screen:scaleBySize(10),
        card_radius = Screen:scaleBySize(14),
        body_separator_color = Blitbuffer.COLOR_GRAY,
        button_layout_mode = "justify",
        top_border_only = false,
    },
    [STYLE_KOBO] = {
        panel_padding_top = Screen:scaleBySize(8),
        panel_padding_bottom = Screen:scaleBySize(2),
        text_button_gap = Screen:scaleBySize(8),
        button_row_separator_width = math.max(1, Screen:scaleBySize(1)),
        content_padding_left = Screen:scaleBySize(20),
        content_padding_right = Screen:scaleBySize(18),
        card_outer_side_margin = Screen:scaleBySize(6),
        card_outer_bottom_margin = Screen:scaleBySize(6),
        card_radius = 0,
        body_separator_color = Blitbuffer.COLOR_LIGHT_GRAY,
        button_layout_mode = "compact_left",
        button_height_scale = 0.72,
        button_icon_scale = 0.8,
        button_compact_gap = Screen:scaleBySize(14),
        top_border_only = false,
    },
    [STYLE_KINDLE] = {
        panel_padding_top = Screen:scaleBySize(12),
        panel_padding_bottom = Screen:scaleBySize(6),
        text_button_gap = Screen:scaleBySize(8),
        button_row_separator_width = math.max(1, Screen:scaleBySize(1.5)),
        content_padding_left = Screen:scaleBySize(20),
        content_padding_right = Screen:scaleBySize(18),
        card_outer_side_margin = 0,
        card_outer_bottom_margin = 0,
        card_radius = 0,
        body_separator_color = Blitbuffer.COLOR_LIGHT_GRAY,
        button_layout_mode = "justify",
        top_border_only = true,
    },
}

-- Helpers --------------------------------------------------------------------

local function trim(text)
    return tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function copyTable(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local copy = {}
    seen[value] = copy
    for k, v in pairs(value) do
        copy[copyTable(k, seen)] = copyTable(v, seen)
    end
    return copy
end

local function fileExists(path)
    if not path or path == "" then return false end
    local f = io.open(path, "rb")
    if f then f:close() return true end
    return false
end

local function htmlEscape(text)
    text = tostring(text or "")
    text = text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")
    return text
end

local function hasHebrewOrArabic(text)
    if type(text) ~= "string" then return false end
    return text:find("[\214-\219][\128-\191]") ~= nil
end

local function getButtonInitial(text)
    if type(text) ~= "string" or text == "" then return "?" end
    return text:sub(1, 1):upper()
end

local function truncateHeader(text)
    text = trim(text):gsub("%s+", " ")
    local tokens = {}
    for token in text:gmatch("%S+") do
        table.insert(tokens, token)
        if #tokens >= 4 then break end
    end
    if #tokens <= 3 then return text end
    return tokens[1] .. " " .. tokens[2] .. " " .. tokens[3] .. "..."
end

local function shouldAnchorTop(boxes)
    if type(boxes) ~= "table" or #boxes == 0 then return false end
    local selection_bottom
    for _, box in ipairs(boxes) do
        if type(box) == "table" and box.y and box.h then
            local b = box.y + box.h
            if not selection_bottom or b > selection_bottom then
                selection_bottom = b
            end
        end
    end
    return selection_bottom and (selection_bottom > (Screen:getHeight() / 2)) or false
end

local function getDocFontFamily(plugin)
    local override = G_reader_settings:readSetting(CFG.FONT_FAMILY)
    if override and override ~= "" then return override end
    if plugin and plugin.ui and plugin.ui.font and plugin.ui.font.font_face and plugin.ui.font.font_face ~= "" then
        return plugin.ui.font.font_face
    end
    local cre_font = G_reader_settings:readSetting("cre_font_family")
    if cre_font and cre_font ~= "" then return cre_font end
    return nil
end

local function getDocFontFace(plugin, size)
    local font_family = getDocFontFamily(plugin)
    if font_family and font_family ~= "" then
        local ok, credoc = pcall(require, "document/credocument")
        if ok and credoc and credoc.engineInit then
            local ok2, cre = pcall(credoc.engineInit, credoc)
            if ok2 and cre and cre.getFontFaceFilenameAndFaceIndex then
                local filename, faceindex = cre.getFontFaceFilenameAndFaceIndex(font_family)
                if not filename then
                    filename, faceindex = cre.getFontFaceFilenameAndFaceIndex(font_family, nil, true)
                end
                if filename then
                    local ok3, face = pcall(Font.getFace, Font, filename, size, faceindex)
                    if ok3 and face then return face end
                end
            end
        end
    end
    return Font:getFace("cfont", size)
end

local function buildFontFaceCss(font_family)
    if not font_family or font_family == "" then return nil end
    local ok, credoc = pcall(require, "document/credocument")
    if not ok or not credoc or not credoc.engineInit then return nil end
    local ok2, cre = pcall(credoc.engineInit, credoc)
    if not ok2 or not cre or not cre.getFontFaceFilenameAndFaceIndex then return nil end
    local ok3, base_filename = pcall(cre.getFontFaceFilenameAndFaceIndex, font_family)
    if not ok3 or not base_filename then
        ok3, base_filename = pcall(cre.getFontFaceFilenameAndFaceIndex, font_family, nil, true)
    end
    if not ok3 or not base_filename then return nil end

    local seen = { [base_filename] = true }
    local css = "@font-face { font-family: '" .. FONT_FACE_ALIAS .. "'; src: url('" .. base_filename .. "') }\n"
    local variants = {
        { bold = false, italic = true, style = "; font-style: italic" },
        { bold = true, italic = false, style = "; font-weight: bold" },
        { bold = true, italic = true, style = "; font-weight: bold; font-style: italic" },
    }
    for _, v in ipairs(variants) do
        local ok4, path = pcall(cre.getFontFaceFilenameAndFaceIndex, font_family, v.bold, v.italic)
        if ok4 and path and not seen[path] then
            seen[path] = true
            css = css .. "@font-face { font-family: '" .. FONT_FACE_ALIAS .. "'; src: url('" .. path .. "')" .. v.style .. " }\n"
        end
    end
    return css
end

local function buildCss(font_family, is_rtl, style_id)
    local face_css = buildFontFaceCss(font_family)
    local face = face_css and FONT_FACE_ALIAS or (font_family or "Noto Sans")
    local rtl_rules = is_rtl and "direction: rtl; text-align: right;" or "direction: ltr; text-align: left;"
    local meta_style = (style_id == STYLE_KINDLE)
        and "margin-top: 0.6em; padding-top: 0.4em; border-top: 1px solid #ccc; font-size: 0.72em; color: #333;"
        or "margin-top: 0.08em; font-size: 0.78em; color: black; font-style: italic; text-transform: uppercase;"

    return (face_css or "") .. [[
@page { margin: 0; font-family: ']] .. face .. [[', 'Noto Sans', sans-serif; }
body { margin: 0; padding: 0; line-height: 1.35; font-family: ']] .. face .. [[', 'Noto Sans', sans-serif; }
p { margin: 0 0 0.35em 0; }
.ft-header { font-size: 1.05em; font-weight: bold; line-height: 1.2; direction: ltr; text-align: left; }
.ft-meta { ]] .. meta_style .. [[ direction: ltr; text-align: left; }
.ft-separator { border-top: 1px solid #ddd; margin: 0.3em 0 0.4em 0; }
.ft-body, .ft-body p { ]] .. rtl_rules .. [[ }
]]
end

-- HTTP / Translation Engines -------------------------------------------------

local function httpPostJson(url, headers_in, payload_tbl)
    local ok_https, https = pcall(require, "ssl.https")
    local ok_ltn, ltn12 = pcall(require, "ltn12")
    local ok_json, json = pcall(require, "json")
    local ok_su, socketutil = pcall(require, "socketutil")
    if not (ok_https and ok_ltn and ok_json) then
        return nil, "HTTP/JSON modules unavailable"
    end

    local body = json.encode(payload_tbl)
    local headers = {
        ["Content-Type"] = "application/json",
        ["Content-Length"] = tostring(#body),
    }
    for k, v in pairs(headers_in or {}) do
        headers[k] = v
    end

    if ok_su and socketutil then
        socketutil:set_timeout(socketutil.LARGE_BLOCK_TIMEOUT, socketutil.LARGE_TOTAL_TIMEOUT)
    end

    local chunks = {}
    local res, code = https.request({
        url = url,
        method = "POST",
        headers = headers,
        source = ltn12.source.string(body),
        sink = ltn12.sink.table(chunks),
    })

    if ok_su and socketutil then
        socketutil:reset_timeout()
    end

    if not res or tonumber(code) ~= 200 then
        return nil, "HTTP " .. tostring(code)
    end

    local ok_dec, data = pcall(json.decode, table.concat(chunks))
    if not ok_dec or type(data) ~= "table" then
        return nil, "Invalid JSON response"
    end
    return data
end

local function translateDeepL(text, target_lang, api_key)
    if not api_key or api_key == "" then
        return nil, _("DeepL API key not set.")
    end
    local is_free = api_key:sub(-3) == ":fx"
    local url = is_free and "https://api-free.deepl.com/v2/translate" or "https://api.deepl.com/v2/translate"
    local lang = (target_lang or "he"):upper()
    if lang == "IW" then lang = "HE" end

    local data, err = httpPostJson(url, {
        ["Authorization"] = "DeepL-Auth-Key " .. api_key,
    }, {
        text = { text },
        target_lang = lang,
    })
    if not data then return nil, err end
    local translated = data.translations and data.translations[1] and data.translations[1].text
    if not translated or translated == "" then
        return nil, "Empty DeepL response"
    end
    return translated
end

local function translateGemini(text, target_lang, api_key)
    if not api_key or api_key == "" then
        return nil, _("Gemini API key not set.")
    end
    local lang_name = target_lang or "he"
    if lang_name:lower() == "he" or lang_name:lower() == "iw" then
        lang_name = "Hebrew"
    end
    local url = "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent?key=" .. api_key
    local sys_prompt = "You are a literary book translator into natural, fluent " .. lang_name .. ". "
        .. "Output ONLY the translation. Never add notes, explanations, alternatives, or parentheses. "
        .. "Never use Hebrew niqqud (vowel marks). "
        .. "If the excerpt is an incomplete fragment or cut off mid-sentence, translate ONLY the exact words given as a fragment — never guess or complete missing words and never ask for more text."

    local data, err = httpPostJson(url, nil, {
        systemInstruction = { parts = { { text = sys_prompt } } },
        contents = { { parts = { { text = text } } } },
        generationConfig = { maxOutputTokens = 1024, temperature = 0.2 },
    })
    if not data then return nil, err end
    local cand = data.candidates and data.candidates[1]
    local parts = cand and cand.content and cand.content.parts
    local out = {}
    if type(parts) == "table" then
        for _, p in ipairs(parts) do
            if type(p.text) == "string" and not p.thought then
                table.insert(out, p.text)
            end
        end
    end
    local translated = trim(table.concat(out, ""))
    translated = translated:gsub("\214[\145-\189]", ""):gsub("\214\191", ""):gsub("\215[\129\130\132\133\135]", "")
    if translated == "" then
        return nil, "Empty Gemini response"
    end
    return translated
end

-- Button widgets -------------------------------------------------------------

local PreviewButton = InputContainer:extend({
    text = nil,
    icon_file = nil,
    face = nil,
    width = nil,
    auto_width = false,
    height = Screen:scaleBySize(44),
    icon_width = KOREADER_ICON_SIZE,
    icon_height = KOREADER_ICON_SIZE,
    bold = true,
    fgcolor = nil,
    callback = nil,
    show_parent = nil,
})

function PreviewButton:init()
    local padding_h = Size.padding.button
    local padding_v = Size.padding.button
    local outer_h = self.height or Screen:scaleBySize(44)
    local inner_h = math.max(1, outer_h - 2 * padding_v)
    local label

    if self.icon_file then
        label = IconWidget:new({
            file = self.icon_file,
            width = self.icon_width,
            height = self.icon_height,
            alpha = true,
            is_icon = true,
        })
    else
        label = TextWidget:new({
            text = self.text or "",
            face = self.face or Font:getFace("cfont", UI_FONT_SIZE),
            bold = self.bold,
            fgcolor = self.fgcolor,
        })
    end

    local label_w = (label:getSize() and label:getSize().w) or 0
    local inner_w
    if self.auto_width or not self.width then
        inner_w = math.max(1, label_w)
    else
        inner_w = math.max(label_w, self.width - 2 * padding_h)
    end

    self.frame = FrameContainer:new({
        show_parent = self.show_parent,
        bordersize = 0,
        background = Blitbuffer.COLOR_WHITE,
        padding_left = padding_h,
        padding_right = padding_h,
        padding_top = padding_v,
        padding_bottom = padding_v,
        CenterContainer:new({
            dimen = Geom:new({ w = inner_w, h = inner_h }),
            label,
        }),
    })

    self.dimen = self.frame:getSize()
    self[1] = self.frame
    self.ges_events = {
        TapSelectButton = { GestureRange:new({ ges = "tap", range = self.dimen }) },
    }
end

function PreviewButton:onTapSelectButton()
    if self.callback then self.callback() end
    return true
end

local TabWord = InputContainer:extend({
    text = nil,
    face = nil,
    bold = false,
    fgcolor = nil,
    callback = nil,
})

function TabWord:init()
    local label = TextWidget:new({
        text = self.text or "",
        face = self.face,
        bold = self.bold,
        fgcolor = self.fgcolor,
    })
    self.dimen = label:getSize()
    self[1] = label
    if self.callback then
        self.ges_events = {
            TapTabWord = { GestureRange:new({ ges = "tap", range = self.dimen }) },
        }
    end
end

function TabWord:onTapTabWord()
    if self.callback then self.callback() end
    return true
end

-- Floating popup widget ------------------------------------------------------

local FloatingTranslatePopup = InputContainer:extend({
    html_body = nil,
    css = nil,
    dialog = nil,
    doc_font_size = Screen:scaleBySize(18),
    button_face = nil,
    button_icon_size = KOREADER_ICON_SIZE,
    button_row_height = Screen:scaleBySize(44),
    style_id = STYLE_CLASSIC,
    popup_position_mode = POS_NEAR_WORD,
    card_height_ratio = 0.35,
    border_thickness = Size.border.thin,
    border_color = Blitbuffer.COLOR_BLACK,
    anchor_top = false,
    boxes = nil,
    actions = nil,
    kindle_tabs = nil,
    close_callback = nil,
})

function FloatingTranslatePopup:init()
    self.dialog = self.dialog or self
    self.dimen = Screen:getSize()
    local layout = STYLE_LAYOUT[self.style_id] or STYLE_LAYOUT[STYLE_CLASSIC]
    local screen_w = Screen:getWidth()
    local screen_h = Screen:getHeight()

    local side_margin = layout.card_outer_side_margin
    local edge_margin = layout.card_outer_bottom_margin
    self.width = screen_w - 2 * side_margin
    local max_popup_h = math.floor(screen_h * self.card_height_ratio) - edge_margin

    if Device:isTouchDevice() then
        local range = Geom:new({ x = 0, y = 0, w = screen_w, h = screen_h })
        self.ges_events = {
            TapClose = { GestureRange:new({ ges = "tap", range = range }) },
            SwipeClose = { GestureRange:new({ ges = "swipe", range = range }) },
        }
    end
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end

    local border_thickness = self.border_thickness or Size.border.thin
    local border_color = self.border_color or Blitbuffer.COLOR_BLACK
    local content_w = math.max(MIN_CONTENT_WIDTH, self.width - layout.content_padding_left - layout.content_padding_right)
    local buttons_full_w = math.max(1, self.width - 2 * border_thickness)

    -- Kindle top tabs
    local tab_rows = {}
    local tab_extra_h = 0
    if type(self.kindle_tabs) == "table" and #self.kindle_tabs > 0 then
        local tabs_w = self:makeKindleTabsRow(content_w)
        local th = (tabs_w:getSize() and tabs_w:getSize().h) or Screen:scaleBySize(24)
        local tw = (tabs_w:getSize() and tabs_w:getSize().w) or 0
        table.insert(tab_rows, HorizontalGroup:new({
            HorizontalSpan:new({ width = layout.content_padding_left }),
            tabs_w,
            HorizontalSpan:new({ width = math.max(0, content_w - tw) }),
            HorizontalSpan:new({ width = layout.content_padding_right }),
        }))
        table.insert(tab_rows, VerticalSpan:new({ width = Screen:scaleBySize(4) }))
        table.insert(tab_rows, LineWidget:new({
            background = layout.body_separator_color,
            dimen = Geom:new({ w = self.width, h = layout.button_row_separator_width }),
        }))
        table.insert(tab_rows, VerticalSpan:new({ width = Screen:scaleBySize(4) }))
        tab_extra_h = th + Screen:scaleBySize(8) + layout.button_row_separator_width
    end

    -- Footer buttons
    local has_buttons = self.actions and #self.actions > 0
    local buttons_widget = has_buttons and self:makeButtons(buttons_full_w, layout) or nil
    local buttons_h = buttons_widget and ((buttons_widget:getSize() and buttons_widget:getSize().h) or self.button_row_height) or 0
    local body_sep_h = (has_buttons and not layout.top_border_only) and layout.button_row_separator_width or 0
    local text_btn_gap = has_buttons and layout.text_button_gap or 0

    local kindle_top_docked = (layout.top_border_only and self.anchor_top) and true or false
    local border_allowance = layout.top_border_only and (kindle_top_docked and 0 or border_thickness) or (2 * border_thickness)
    local kindle_end_line_h = kindle_top_docked and math.max(1, border_thickness) or 0

    local fixed_h = layout.panel_padding_top + tab_extra_h + text_btn_gap + body_sep_h + buttons_h
        + layout.panel_padding_bottom + border_allowance + kindle_end_line_h
    local min_html_h = Screen:scaleBySize(36)
    local max_html_h = math.max(max_popup_h - fixed_h, min_html_h)

    self.htmlwidget = self:makeHtmlWidget(content_w, max_html_h)
    local html_h = max_html_h
    local natural_h = self:getHtmlContentHeight(self.htmlwidget)
    if natural_h and natural_h < max_html_h then
        html_h = math.max(min_html_h, math.ceil(natural_h) + Screen:scaleBySize(6))
        html_h = math.min(html_h, max_html_h)
        if html_h < max_html_h then
            self.htmlwidget = self:makeHtmlWidget(content_w, html_h)
        end
    end

    self.height = fixed_h + html_h

    local body_rows = {}
    local frame_bordersize = layout.top_border_only and 0 or border_thickness

    if layout.top_border_only and not kindle_top_docked then
        table.insert(body_rows, LineWidget:new({
            background = border_color,
            dimen = Geom:new({ w = self.width, h = math.max(1, border_thickness) }),
        }))
    end
    table.insert(body_rows, VerticalSpan:new({ width = layout.panel_padding_top }))
    for _, r in ipairs(tab_rows) do table.insert(body_rows, r) end
    table.insert(body_rows, HorizontalGroup:new({
        HorizontalSpan:new({ width = layout.content_padding_left }),
        self.htmlwidget,
        HorizontalSpan:new({ width = layout.content_padding_right }),
    }))
    if has_buttons then
        table.insert(body_rows, VerticalSpan:new({ width = text_btn_gap }))
        if body_sep_h > 0 then
            table.insert(body_rows, LineWidget:new({
                background = layout.body_separator_color,
                dimen = Geom:new({ w = buttons_full_w, h = body_sep_h }),
            }))
        end
        table.insert(body_rows, buttons_widget)
    end
    table.insert(body_rows, VerticalSpan:new({ width = layout.panel_padding_bottom }))
    if kindle_end_line_h > 0 then
        table.insert(body_rows, LineWidget:new({
            background = border_color,
            dimen = Geom:new({ w = self.width, h = kindle_end_line_h }),
        }))
    end

    self.container = FrameContainer:new({
        background = Blitbuffer.COLOR_WHITE,
        bordersize = frame_bordersize,
        color = border_color,
        radius = layout.card_radius,
        margin = 0,
        padding = 0,
        VerticalGroup:new(body_rows),
    })

    local card_row = HorizontalGroup:new({
        HorizontalSpan:new({ width = side_margin }),
        self.container,
        HorizontalSpan:new({ width = side_margin }),
    })

    local actual_h = (card_row:getSize() and card_row:getSize().h) or self.height
    self.height = actual_h

    local gap = Screen:scaleBySize(14)
    local sel_top, sel_bottom
    if self.popup_position_mode ~= POS_SCREEN_EDGE and self.style_id ~= STYLE_KINDLE then
        for _, box in ipairs(self.boxes or {}) do
            if type(box) == "table" and box.y and box.h then
                local y0, y1 = box.y, box.y + box.h
                sel_top = sel_top and math.min(sel_top, y0) or y0
                sel_bottom = sel_bottom and math.max(sel_bottom, y1) or y1
            end
        end
    end

    local target_y
    if sel_top and sel_bottom then
        local top_c = sel_top - gap - self.height
        local bot_c = sel_bottom + gap
        local fits_top = top_c >= edge_margin
        local fits_bot = (bot_c + self.height) <= (screen_h - edge_margin)
        if self.anchor_top and fits_top then
            target_y = top_c
        elseif not self.anchor_top and fits_bot then
            target_y = bot_c
        elseif fits_top then
            target_y = top_c
        elseif fits_bot then
            target_y = bot_c
        else
            target_y = math.max(edge_margin, math.min(self.anchor_top and top_c or bot_c, screen_h - self.height - edge_margin))
        end
    else
        target_y = self.anchor_top and edge_margin or (screen_h - self.height - edge_margin)
    end

    local top_y = math.max(0, math.floor(target_y))
    self.card_rect = Geom:new({
        x = side_margin,
        y = top_y,
        w = self.width,
        h = self.height,
    })

    self[1] = VerticalGroup:new({
        VerticalSpan:new({ width = top_y }),
        card_row,
    })
end

function FloatingTranslatePopup:makeKindleTabsRow(width)
    local tabs = self.kindle_tabs
    local face = Font:getFace("cfont", 16)
    local gap = Screen:scaleBySize(18)
    local bar_h = Screen:scaleBySize(3)
    local widgets = {}

    for idx, tab in ipairs(tabs) do
        if idx > 1 then table.insert(widgets, HorizontalSpan:new({ width = gap })) end
        local lbl = TabWord:new({
            text = tab.label,
            face = face,
            bold = tab.active and true or false,
            fgcolor = tab.active and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_GRAY,
            callback = tab.callback,
        })
        local lw = (lbl:getSize() and lbl:getSize().w) or 0
        local ind = tab.active
            and LineWidget:new({ background = Blitbuffer.COLOR_BLACK, dimen = Geom:new({ w = lw, h = bar_h }) })
            or VerticalSpan:new({ width = bar_h })
        table.insert(widgets, VerticalGroup:new({ align = "left", lbl, VerticalSpan:new({ width = Screen:scaleBySize(3) }), ind }))
    end
    return HorizontalGroup:new(widgets)
end

function FloatingTranslatePopup:makeButtons(width, layout)
    local btn_h = self.button_row_height or Screen:scaleBySize(44)
    local icon_sz = self.button_icon_size or KOREADER_ICON_SIZE
    local count = #self.actions

    if layout.button_layout_mode == "compact_left" then
        local ch = math.floor(btn_h * (layout.button_height_scale or 1))
        local ci = math.floor(icon_sz * (layout.button_icon_scale or 1))
        local gap = layout.button_compact_gap or Screen:scaleBySize(12)
        local widgets = {}
        for i, item in ipairs(self.actions) do
            if i > 1 then table.insert(widgets, HorizontalSpan:new({ width = gap })) end
            table.insert(widgets, PreviewButton:new({
                text = item.spec.text,
                icon_file = item.spec.icon_file,
                face = self.button_face,
                auto_width = true,
                height = ch,
                icon_width = ci,
                icon_height = ci,
                show_parent = self,
                callback = function()
                    UIManager:close(self)
                    if item.callback then item.callback() end
                end,
            }))
        end
        local group = HorizontalGroup:new(widgets)
        local gw = (group:getSize() and group:getSize().w) or 0
        local lm = layout.content_padding_left or 0
        return HorizontalGroup:new({
            HorizontalSpan:new({ width = lm }),
            group,
            HorizontalSpan:new({ width = math.max(0, width - lm - gw) }),
        })
    end

    local sep_w = layout.button_row_separator_width
    local avail = math.max(1, width - sep_w * math.max(0, count - 1))
    local per_w = math.floor(avail / count)
    local widgets = {}
    for i, item in ipairs(self.actions) do
        if i > 1 then
            table.insert(widgets, LineWidget:new({
                background = layout.body_separator_color,
                dimen = Geom:new({ w = sep_w, h = btn_h }),
            }))
        end
        table.insert(widgets, PreviewButton:new({
            text = item.spec.text,
            icon_file = item.spec.icon_file,
            face = self.button_face,
            width = per_w,
            height = btn_h,
            icon_width = icon_sz,
            icon_height = icon_sz,
            show_parent = self,
            callback = function()
                UIManager:close(self)
                if item.callback then item.callback() end
            end,
        }))
    end
    return HorizontalGroup:new(widgets)
end

function FloatingTranslatePopup:makeHtmlWidget(content_w, height)
    return ScrollHtmlWidget:new({
        html_body = self.html_body,
        is_xhtml = true,
        css = self.css,
        default_font_size = self.doc_font_size,
        width = content_w,
        height = height,
        scroll_bar_width = Screen:scaleBySize(6),
        text_scroll_span = Screen:scaleBySize(8),
        dialog = self.dialog,
    })
end

function FloatingTranslatePopup:getHtmlContentHeight(widget)
    if not widget or not widget.getSinglePageHeight then return nil end
    local ok, h = pcall(function() return widget:getSinglePageHeight() end)
    if ok and type(h) == "number" and h > 0 then return h end
    return nil
end

function FloatingTranslatePopup:onShow()
    UIManager:setDirty(self.dialog, function() return "ui", self.container.dimen end)
end

function FloatingTranslatePopup:onCloseWidget()
    local rect = self.card_rect or (self.container and self.container.dimen)
    UIManager:setDirty(nil, function() return "ui", rect end)
end

function FloatingTranslatePopup:onClose()
    UIManager:close(self)
    if self.close_callback then pcall(self.close_callback) end
    return true
end

function FloatingTranslatePopup:onTapClose(_, ges)
    local rect = self.card_rect or (self.container and self.container.dimen)
    if ges and ges.pos and rect and ges.pos:notIntersectWith(rect) then
        return self:onClose()
    end
    return false
end

function FloatingTranslatePopup:onSwipeClose(_, ges)
    if ges and ges.direction == (self.anchor_top and "north" or "south") then
        return self:onClose()
    end
    return false
end

-- Main Plugin ----------------------------------------------------------------

local FloatingTranslate = WidgetContainer:extend({
    name = "floatingtranslate",
    is_doc_only = true,
})

function FloatingTranslate:init()
    self.current_popup = nil
    self.selection_snapshot = nil
    if self.ui and self.ui.menu then
        self.ui.menu:registerToMainMenu(self)
    end
    self:patchTranslator()
end

-- Settings getters -----------------------------------------------------------

function FloatingTranslate:isEnabled() return G_reader_settings:nilOrTrue(CFG.ENABLED) end
function FloatingTranslate:showHeader() return G_reader_settings:nilOrTrue(CFG.SHOW_HEADER) end

function FloatingTranslate:getPopupStyle()
    local s = G_reader_settings:readSetting(CFG.STYLE)
    return STYLE_LAYOUT[s] and s or STYLE_CLASSIC
end

function FloatingTranslate:getPositionMode()
    if self:getPopupStyle() == STYLE_KINDLE then return POS_SCREEN_EDGE end
    return G_reader_settings:readSetting(CFG.POSITION) == POS_SCREEN_EDGE and POS_SCREEN_EDGE or POS_NEAR_WORD
end

function FloatingTranslate:getCardHeightRatio()
    local r = G_reader_settings:readSetting(CFG.CARD_HEIGHT)
    return type(r) == "number" and math.max(0.20, math.min(0.70, r)) or 0.35
end

function FloatingTranslate:getFontSize()
    local s = G_reader_settings:readSetting(CFG.FONT_SIZE)
    return type(s) == "number" and s or 18
end

function FloatingTranslate:getBorderThickness()
    local t = G_reader_settings:readSetting(CFG.BORDER_THICKNESS)
    return type(t) == "number" and t or Size.border.thin
end

function FloatingTranslate:getBorderDarkness()
    local d = G_reader_settings:readSetting(CFG.BORDER_DARKNESS)
    return type(d) == "number" and math.max(0, math.min(1, d)) or 1.0
end

function FloatingTranslate:getBorderColor()
    local level = math.max(0, math.min(255, math.floor((1 - self:getBorderDarkness()) * 255 + 0.5)))
    return Blitbuffer.Color8(level)
end

function FloatingTranslate:getEngine()
    local e = G_reader_settings:readSetting(CFG.ENGINE)
    if e == ENGINE_DEEPL or e == ENGINE_GEMINI then return e end
    return ENGINE_GOOGLE
end

function FloatingTranslate:getTargetLang()
    local saved = G_reader_settings:readSetting(CFG.TARGET_LANG)
    if type(saved) == "string" and saved ~= "" then return saved end
    return G_reader_settings:readSetting("translator_to_language") or "he"
end

function FloatingTranslate:getApiKey(engine_name)
    local setting_key = (engine_name == ENGINE_DEEPL) and CFG.DEEPL_KEY or CFG.GEMINI_KEY
    local saved = G_reader_settings:readSetting(setting_key)
    if type(saved) == "string" and trim(saved) ~= "" then return trim(saved) end
    -- Optional apikeys.lua inside the plugin folder so you don't have to type keys on Kindle
    if self.path then
        local ok, tbl = pcall(dofile, self.path .. "/apikeys.lua")
        if ok and type(tbl) == "table" and type(tbl[engine_name]) == "string" and trim(tbl[engine_name]) ~= "" then
            return trim(tbl[engine_name])
        end
    end
    return nil
end

-- Button visibility / order / custom labels & icons --------------------------

function FloatingTranslate:isActionVisible(id)
    local saved = G_reader_settings:readSetting(CFG.VISIBLE_ACTIONS)
    if type(saved) ~= "table" or saved[id] == nil then return true end
    return saved[id] and true or false
end

function FloatingTranslate:setActionVisible(id, visible)
    local saved = G_reader_settings:readSetting(CFG.VISIBLE_ACTIONS)
    if type(saved) ~= "table" then saved = {} end
    saved[id] = visible and true or false
    G_reader_settings:saveSetting(CFG.VISIBLE_ACTIONS, saved)
end

function FloatingTranslate:getActionOrder()
    local saved = G_reader_settings:readSetting(CFG.ACTIONS_ORDER)
    local order, seen = {}, {}
    if type(saved) == "table" then
        for _, id in ipairs(saved) do
            if ACTION_BY_ID[id] and not seen[id] then
                seen[id] = true
                table.insert(order, id)
            end
        end
    end
    for _, a in ipairs(ACTIONS) do
        if not seen[a.id] then
            seen[a.id] = true
            table.insert(order, a.id)
        end
    end
    return order
end

function FloatingTranslate:moveAction(id, dir)
    local order = self:getActionOrder()
    for pos, cur in ipairs(order) do
        if cur == id then
            local target = pos + dir
            if target >= 1 and target <= #order then
                order[pos], order[target] = order[target], order[pos]
                G_reader_settings:saveSetting(CFG.ACTIONS_ORDER, order)
            end
            return
        end
    end
end

function FloatingTranslate:getActionCustomLabel(id)
    local saved = G_reader_settings:readSetting(CFG.CUSTOM_LABELS)
    local lbl = type(saved) == "table" and saved[id] or nil
    return (type(lbl) == "string" and trim(lbl) ~= "") and trim(lbl) or nil
end

function FloatingTranslate:setActionCustomLabel(id, text)
    local saved = G_reader_settings:readSetting(CFG.CUSTOM_LABELS)
    if type(saved) ~= "table" then saved = {} end
    local t = trim(text)
    saved[id] = (t ~= "") and t or nil
    G_reader_settings:saveSetting(CFG.CUSTOM_LABELS, saved)
end

function FloatingTranslate:getCustomIconsDir()
    if not self.path then return nil end
    local own = self.path .. "/floatingdictionary-images"
    if lfs.attributes(own, "mode") == "directory" then return own end
    -- Reuse icons from Floating-Dictionary if installed alongside
    local parent = self.path:match("^(.*)/[^/]+$")
    if parent then
        local sibling = parent .. "/Floating-Dictionary.koplugin/floatingdictionary-images"
        if lfs.attributes(sibling, "mode") == "directory" then return sibling end
    end
    return own
end

function FloatingTranslate:getActionCustomIcon(id)
    local saved = G_reader_settings:readSetting(CFG.CUSTOM_ICONS)
    local fn = type(saved) == "table" and saved[id] or nil
    if type(fn) ~= "string" or fn == "" then return nil end
    local dir = self:getCustomIconsDir()
    local full = dir and (dir .. "/" .. fn) or nil
    return fileExists(full) and full or nil
end

function FloatingTranslate:getActionSpec(action)
    local icon = self:getActionCustomIcon(action.id)
    if icon then return { icon_file = icon } end
    local custom = self:getActionCustomLabel(action.id)
    return { text = custom or getButtonInitial(action.short_label or action.label) }
end

-- Selection & Reader actions -------------------------------------------------

function FloatingTranslate:rememberSelection()
    local hl = self.ui and self.ui.highlight
    if not hl then
        self.selection_snapshot = nil
        return nil
    end
    self.selection_snapshot = {
        highlight = hl,
        selected_text = copyTable(hl.selected_text),
        hold_pos = copyTable(hl.hold_pos),
    }
    local sel = hl.selected_text
    if type(sel) == "table" then
        if type(sel.sboxes) == "table" then
            if sel.sboxes.y and sel.sboxes.h then return { sel.sboxes } end
            if #sel.sboxes > 0 then return sel.sboxes end
        end
        if sel.pos0 and sel.pos1 and self.ui and self.ui.document and self.ui.document.getScreenBoxesFromPositions then
            local ok, sboxes = pcall(function()
                return self.ui.document:getScreenBoxesFromPositions(sel.pos0, sel.pos1)
            end)
            if ok and type(sboxes) == "table" and #sboxes > 0 then
                return sboxes
            end
        end
    end
    local hp = hl.hold_pos
    if type(hp) == "table" and hp.y then
        local line_h = Screen:scaleBySize(28)
        return { { x = hp.x or 0, y = math.max(0, hp.y - line_h), w = 1, h = line_h * 2 } }
    end
    return nil
end

function FloatingTranslate:restoreSelection()
    local snap = self.selection_snapshot
    local hl = (snap and snap.highlight) or (self.ui and self.ui.highlight)
    if not hl then return nil end
    if snap then
        if snap.selected_text then hl.selected_text = copyTable(snap.selected_text) end
        if snap.hold_pos then hl.hold_pos = copyTable(snap.hold_pos) end
        hl.is_word_selection = false
    end
    return hl
end

function FloatingTranslate:clearSelection()
    local hl = (self.selection_snapshot and self.selection_snapshot.highlight) or (self.ui and self.ui.highlight)
    self.selection_snapshot = nil
    if hl and type(hl.clear) == "function" then
        local ok, clear_id = pcall(function()
            return type(hl.getClearId) == "function" and hl:getClearId() or nil
        end)
        if ok and clear_id then
            pcall(function() hl:clear(clear_id) end)
        else
            pcall(function() hl:clear() end)
        end
    end
    if self.ui and self.ui.handleEvent then
        pcall(function() self.ui:handleEvent(Event:new("ClearSelection")) end)
    end
end

function FloatingTranslate:runAction(action_id, source_text)
    if action_id == "highlight" then
        local hl = self:restoreSelection()
        if not (hl and hl.selected_text and hl.selected_text.pos0 and hl.selected_text.pos1) then
            UIManager:show(Notification:new({ text = _("No selection to highlight.") }))
            return
        end
        UIManager:scheduleIn(0.05, function()
            pcall(function()
                if type(hl.showHighlightPrompt) == "function" then
                    hl:showHighlightPrompt(function() self.selection_snapshot = nil end)
                elseif type(hl.saveHighlight) == "function" then
                    hl:saveHighlight(true)
                    if type(hl.clear) == "function" then hl:clear() end
                    self.selection_snapshot = nil
                end
            end)
        end)
    elseif action_id == "copy" then
        Device.input.setClipboardText(util.cleanupSelectedText(source_text))
        self:clearSelection()
        UIManager:show(Notification:new({ text = _("Selection copied to clipboard.") }))
    elseif action_id == "search_book" then
        self:clearSelection()
        UIManager:scheduleIn(0.05, function()
            if self.ui and self.ui.handleEvent then
                pcall(function() self.ui:handleEvent(Event:new("ShowFulltextSearchInput", source_text)) end)
            end
        end)
    elseif action_id == "wikipedia" then
        NetworkMgr:runWhenOnline(function()
            self:clearSelection()
            if self.ui and self.ui.handleEvent then
                pcall(function() self.ui:handleEvent(Event:new("LookupWikipedia", source_text, false)) end)
            end
        end)
    elseif action_id == "vocabulary" then
        local book_title = (self.ui.doc_props and self.ui.doc_props.display_title) or _("Translation")
        if self.ui and self.ui.vocabulary_builder then
            self:restoreSelection()
            pcall(function()
                self.ui:handleEvent(Event:new("WordLookedUp", source_text, book_title, true))
            end)
            UIManager:show(Notification:new({ text = T(_("Saved \"%1\" to Vocabulary Builder."), truncateHeader(source_text)) }))
        else
            UIManager:show(Notification:new({ text = _("Vocabulary Builder plugin not enabled.") }))
        end
    end
end

-- Show popup -----------------------------------------------------------------

function FloatingTranslate:closeCurrentPopup()
    if self.current_popup then
        local p = self.current_popup
        self.current_popup = nil
        pcall(function() UIManager:close(p) end)
    end
end

function FloatingTranslate:showFloatingTranslation(source_text, translated_text, engine_label, boxes)
    self:closeCurrentPopup()

    local is_rtl = hasHebrewOrArabic(translated_text)
    local style_id = self:getPopupStyle()
    local font_family = getDocFontFamily(self)
    local font_size = self:getFontSize()
    local css = buildCss(font_family, is_rtl, style_id)

    local p_open = is_rtl and '<p align="right" dir="rtl" style="text-align: right; direction: rtl;">' or '<p>'
    local escaped_body = htmlEscape(trim(translated_text))
    escaped_body = escaped_body:gsub("\r\n", "\n"):gsub("\r", "\n")
    escaped_body = escaped_body:gsub("\n\n+", "</p>" .. p_open):gsub("\n", "<br/>")

    local header_html = self:showHeader()
        and ('<div class="ft-header">' .. htmlEscape(truncateHeader(source_text)) .. '</div>') or ""
    local meta_html = '<div class="ft-meta">' .. htmlEscape(engine_label) .. '</div>'
    local sep_html = '<div class="ft-separator"></div>'
    local dir_attr = is_rtl and ' dir="rtl" align="right" style="text-align: right; direction: rtl;"' or ''
    local body_html = '<div class="ft-body"' .. dir_attr .. '>' .. p_open .. escaped_body .. '</p></div>'

    local html_body
    if style_id == STYLE_KOBO or style_id == STYLE_KINDLE then
        html_body = table.concat({ header_html, sep_html, body_html, meta_html }, "\n")
    else
        html_body = table.concat({ header_html, meta_html, sep_html, body_html }, "\n")
    end

    local visible_actions = {}
    for _, id in ipairs(self:getActionOrder()) do
        if self:isActionVisible(id) and ACTION_BY_ID[id] then
            table.insert(visible_actions, ACTION_BY_ID[id])
        end
    end

    local action_specs = {}
    local kindle_tabs = nil
    local plugin = self

    if style_id == STYLE_KINDLE then
        kindle_tabs = { { label = _("Translate"), active = true } }
        for _, action in ipairs(visible_actions) do
            table.insert(kindle_tabs, {
                label = self:getActionCustomLabel(action.id) or action.label,
                callback = function()
                    plugin:closeCurrentPopup()
                    plugin:runAction(action.id, source_text)
                end,
            })
        end
    else
        for _, action in ipairs(visible_actions) do
            table.insert(action_specs, {
                spec = self:getActionSpec(action),
                callback = function()
                    plugin.current_popup = nil
                    plugin:runAction(action.id, source_text)
                end,
            })
        end
    end

    local btn_scale = font_size / UI_FONT_SIZE
    local popup = FloatingTranslatePopup:new({
        html_body = html_body,
        css = css,
        doc_font_size = Screen:scaleBySize(font_size),
        button_face = getDocFontFace(self, font_size),
        button_icon_size = Screen:scaleBySize(24 * btn_scale),
        button_row_height = Screen:scaleBySize(44 * btn_scale),
        style_id = style_id,
        popup_position_mode = self:getPositionMode(),
        card_height_ratio = self:getCardHeightRatio(),
        border_thickness = self:getBorderThickness(),
        border_color = self:getBorderColor(),
        anchor_top = shouldAnchorTop(boxes),
        boxes = boxes,
        actions = action_specs,
        kindle_tabs = kindle_tabs,
        close_callback = function()
            plugin.current_popup = nil
            plugin:clearSelection()
        end,
    })

    self.current_popup = popup
    UIManager:show(popup)
end

-- Translator Hook ------------------------------------------------------------

function FloatingTranslate:patchTranslator()
    Translator._ft_owner = self
    if Translator._ft_orig_showTranslation then return end

    Translator._ft_orig_showTranslation = Translator.showTranslation

    Translator.showTranslation = function(translator_self, text, detailed_view, source_lang, target_lang, from_highlight, index)
        local plugin = Translator._ft_owner
        if not plugin or not plugin:isEnabled() then
            return Translator._ft_orig_showTranslation(
                translator_self, text, detailed_view, source_lang, target_lang, from_highlight, index
            )
        end

        local boxes = plugin:rememberSelection()
        local clean_text = trim(text)
        if clean_text == "" then return end

        local engine = plugin:getEngine()
        local to_lang = target_lang or plugin:getTargetLang()
        NetworkMgr:runWhenOnline(function()
            local translated, err, engine_label

            local function tryGoogle()
                local ok, res = pcall(function()
                    return translator_self:translate(clean_text, target_lang, source_lang)
                end)
                if ok and type(res) == "string" and trim(res) ~= "" then
                    return res, nil
                end
                return nil, tostring(res)
            end

            if engine == ENGINE_GEMINI then
                engine_label = "Gemini"
                translated, err = translateGemini(clean_text, to_lang, plugin:getApiKey(ENGINE_GEMINI))

                -- Fallback to DeepL if Gemini fails (quota / error)
                if not translated or trim(translated) == "" then
                    logger.warn("FloatingTranslate Gemini failed, falling back to DeepL:", err)
                    local deepl_key = plugin:getApiKey(ENGINE_DEEPL)
                    if deepl_key and deepl_key ~= "" and deepl_key ~= "המפתח_שלך_מ_DeepL" then
                        translated, err = translateDeepL(clean_text, to_lang, deepl_key)
                        if translated and trim(translated) ~= "" then
                            engine_label = "DeepL (Fallback)"
                        end
                    end
                end

                -- Fallback to Google Translate if DeepL also fails or has no key
                if not translated or trim(translated) == "" then
                    logger.warn("FloatingTranslate DeepL fallback failed, falling back to Google:", err)
                    translated, err = tryGoogle()
                    if translated and trim(translated) ~= "" then
                        engine_label = "Google Translate (Fallback)"
                    end
                end
            elseif engine == ENGINE_DEEPL then
                engine_label = "DeepL"
                translated, err = translateDeepL(clean_text, to_lang, plugin:getApiKey(ENGINE_DEEPL))
                if not translated or trim(translated) == "" then
                    logger.warn("FloatingTranslate DeepL failed, falling back to Google:", err)
                    translated, err = tryGoogle()
                    if translated and trim(translated) ~= "" then
                        engine_label = "Google Translate (Fallback)"
                    end
                end
            else
                engine_label = "Google Translate"
                translated, err = tryGoogle()
            end

            if translated and trim(translated) ~= "" then
                plugin:showFloatingTranslation(clean_text, translated, engine_label, boxes)
            else
                logger.warn("FloatingTranslate error:", err)
                UIManager:show(Notification:new({ text = T(_("Translation failed: %1"), tostring(err or "")) }))
            end
        end)
    end
end

function FloatingTranslate:onSuspend() self:closeCurrentPopup() end

function FloatingTranslate:destroy()
    self:closeCurrentPopup()
    if Translator._ft_owner == self then Translator._ft_owner = nil end
    if WidgetContainer.destroy then WidgetContainer.destroy(self) end
end

-- Menus ----------------------------------------------------------------------

function FloatingTranslate:genFontFamilyMenu()
    local items = {
        {
            text = _("Use book font (default)"),
            radio = true,
            checked_func = function() return G_reader_settings:readSetting(CFG.FONT_FAMILY) == nil end,
            callback = function() G_reader_settings:delSetting(CFG.FONT_FAMILY) end,
        },
    }
    local ok, credoc = pcall(require, "document/credocument")
    if not (ok and credoc and credoc.engineInit) then return items end
    local ok2, cre = pcall(credoc.engineInit, credoc)
    if not (ok2 and cre and cre.getFontFaces) then return items end
    local ok3, fonts = pcall(cre.getFontFaces)
    if not (ok3 and fonts) then return items end
    table.sort(fonts, function(a, b) return a:lower() < b:lower() end)

    for _, font_name in ipairs(fonts) do
        table.insert(items, {
            text = font_name,
            radio = true,
            checked_func = function() return G_reader_settings:readSetting(CFG.FONT_FAMILY) == font_name end,
            callback = function() G_reader_settings:saveSetting(CFG.FONT_FAMILY, font_name) end,
        })
    end
    items.max_per_page = 8
    return items
end

function FloatingTranslate:genButtonsMenu()
    local order = self:getActionOrder()
    self._sel_btn = self._sel_btn or order[1]
    local function refresh(tm)
        if tm then tm.item_table = self:genButtonsMenu(); tm:updateItems() end
    end

    local items = {
        {
            text_func = function() return T(_("Move up: %1"), ACTION_BY_ID[self._sel_btn].label) end,
            keep_menu_open = true,
            callback = function(tm) self:moveAction(self._sel_btn, -1); refresh(tm) end,
        },
        {
            text_func = function() return T(_("Move down: %1"), ACTION_BY_ID[self._sel_btn].label) end,
            keep_menu_open = true,
            callback = function(tm) self:moveAction(self._sel_btn, 1); refresh(tm) end,
        },
        {
            text_func = function()
                local v = self:isActionVisible(self._sel_btn)
                return T(v and _("Hide: %1") or _("Show: %1"), ACTION_BY_ID[self._sel_btn].label)
            end,
            keep_menu_open = true,
            callback = function(tm) self:setActionVisible(self._sel_btn, not self:isActionVisible(self._sel_btn)); refresh(tm) end,
        },
        {
            text_func = function()
                local a = ACTION_BY_ID[self._sel_btn]
                local cur = self:getActionCustomLabel(self._sel_btn) or getButtonInitial(a.short_label or a.label)
                return T(_("Button text: %1 (\"%2\")"), a.label, cur)
            end,
            keep_menu_open = true,
            callback = function(tm)
                local dlg
                dlg = InputDialog:new({
                    title = T(_("Button text: %1"), ACTION_BY_ID[self._sel_btn].label),
                    input = self:getActionCustomLabel(self._sel_btn) or "",
                    buttons = {{
                        { text = _("Cancel"), id = "close", callback = function() UIManager:close(dlg) end },
                        { text = _("Save"), is_enter_default = true, callback = function()
                            self:setActionCustomLabel(self._sel_btn, dlg:getInputText())
                            UIManager:close(dlg)
                            refresh(tm)
                        end },
                    }},
                })
                UIManager:show(dlg)
                dlg:onShowKeyboard()
            end,
        },
        {
            text_func = function()
                local p = self:getActionCustomIcon(self._sel_btn)
                return T(_("Button icon: %1"), p and p:match("([^/]+)$") or _("none"))
            end,
            separator = true,
            keep_menu_open = true,
            sub_item_table_func = function()
                local sub = {{
                    text = _("None (use text)"),
                    radio = true,
                    checked_func = function() return self:getActionCustomIcon(self._sel_btn) == nil end,
                    callback = function()
                        local s = G_reader_settings:readSetting(CFG.CUSTOM_ICONS) or {}
                        s[self._sel_btn] = nil
                        G_reader_settings:saveSetting(CFG.CUSTOM_ICONS, s)
                    end,
                }}
                local dir = self:getCustomIconsDir()
                local ok, iter, obj = pcall(lfs.dir, dir or "")
                if ok then
                    local files = {}
                    for entry in iter, obj do
                        if entry:lower():match("%.svg$") then table.insert(files, entry) end
                    end
                    table.sort(files)
                    for _, fn in ipairs(files) do
                        table.insert(sub, {
                            text = fn,
                            radio = true,
                            checked_func = function() return self:getActionCustomIcon(self._sel_btn) == (dir .. "/" .. fn) end,
                            callback = function()
                                local s = G_reader_settings:readSetting(CFG.CUSTOM_ICONS) or {}
                                s[self._sel_btn] = fn
                                G_reader_settings:saveSetting(CFG.CUSTOM_ICONS, s)
                            end,
                        })
                    end
                end
                return sub
            end,
        },
    }

    for pos, id in ipairs(order) do
        local a = ACTION_BY_ID[id]
        table.insert(items, {
            text_func = function()
                return T("%1. %2 (%3)", pos, a.label, self:isActionVisible(id) and _("shown") or _("hidden"))
            end,
            radio = true,
            checked_func = function() return self._sel_btn == id end,
            keep_menu_open = true,
            callback = function(tm) self._sel_btn = id; refresh(tm) end,
        })
    end
    return items
end

function FloatingTranslate:showApiKeyDialog(engine_name, title)
    local setting_key = (engine_name == ENGINE_DEEPL) and CFG.DEEPL_KEY or CFG.GEMINI_KEY
    local dlg
    dlg = InputDialog:new({
        title = title,
        description = _("Paste API key here, or put it in apikeys.lua inside the plugin folder."),
        input = G_reader_settings:readSetting(setting_key) or "",
        buttons = {{
            { text = _("Cancel"), id = "close", callback = function() UIManager:close(dlg) end },
            { text = _("Save"), is_enter_default = true, callback = function()
                G_reader_settings:saveSetting(setting_key, trim(dlg:getInputText()))
                UIManager:close(dlg)
            end },
        }},
    })
    UIManager:show(dlg)
    dlg:onShowKeyboard()
end

function FloatingTranslate:addToMainMenu(menu_items)
    menu_items.floatingtranslate = {
        text = _("Floating Translate"),
        sorting_hint = "setting",
        sub_item_table = {
            {
                text = _("Enable Floating Translate"),
                checked_func = function() return self:isEnabled() end,
                callback = function() G_reader_settings:saveSetting(CFG.ENABLED, not self:isEnabled()) end,
                separator = true,
            },
            {
                text_func = function() return T(_("Translation engine: %1"), self:getEngine()) end,
                sub_item_table = {
                    {
                        text = _("Google Translate (KOReader default)"),
                        radio = true,
                        checked_func = function() return self:getEngine() == ENGINE_GOOGLE end,
                        callback = function() G_reader_settings:saveSetting(CFG.ENGINE, ENGINE_GOOGLE) end,
                    },
                    {
                        text = _("DeepL (API key)"),
                        radio = true,
                        checked_func = function() return self:getEngine() == ENGINE_DEEPL end,
                        callback = function() G_reader_settings:saveSetting(CFG.ENGINE, ENGINE_DEEPL) end,
                    },
                    {
                        text = _("Gemini (API key)"),
                        radio = true,
                        checked_func = function() return self:getEngine() == ENGINE_GEMINI end,
                        callback = function() G_reader_settings:saveSetting(CFG.ENGINE, ENGINE_GEMINI) end,
                        separator = true,
                    },
                    {
                        text = _("Set DeepL API key"),
                        keep_menu_open = true,
                        callback = function() self:showApiKeyDialog(ENGINE_DEEPL, _("DeepL API key")) end,
                    },
                    {
                        text = _("Set Gemini API key"),
                        keep_menu_open = true,
                        callback = function() self:showApiKeyDialog(ENGINE_GEMINI, _("Gemini API key")) end,
                    },
                },
                separator = true,
            },
            {
                text_func = function()
                    local f = G_reader_settings:readSetting(CFG.FONT_FAMILY)
                    return f and T(_("Preview font: %1"), f) or _("Preview font")
                end,
                sub_item_table_func = function() return self:genFontFamilyMenu() end,
            },
            {
                text_func = function() return T(_("Popup style: %1"), self:getPopupStyle()) end,
                sub_item_table = {
                    { text = _("Classic"), radio = true, checked_func = function() return self:getPopupStyle() == STYLE_CLASSIC end, callback = function() G_reader_settings:saveSetting(CFG.STYLE, STYLE_CLASSIC) end },
                    { text = _("Kobo"), radio = true, checked_func = function() return self:getPopupStyle() == STYLE_KOBO end, callback = function() G_reader_settings:saveSetting(CFG.STYLE, STYLE_KOBO) end },
                    { text = _("Kindle"), radio = true, checked_func = function() return self:getPopupStyle() == STYLE_KINDLE end, callback = function() G_reader_settings:saveSetting(CFG.STYLE, STYLE_KINDLE) end },
                },
            },
            {
                text_func = function()
                    return T(_("Popup position: %1"), self:getPositionMode() == POS_SCREEN_EDGE and _("Screen edge") or _("Near word"))
                end,
                sub_item_table = {
                    { text = _("Near word"), radio = true, checked_func = function() return self:getPositionMode() == POS_NEAR_WORD end, callback = function() G_reader_settings:saveSetting(CFG.POSITION, POS_NEAR_WORD) end },
                    { text = _("Screen edge"), radio = true, checked_func = function() return self:getPositionMode() == POS_SCREEN_EDGE end, callback = function() G_reader_settings:saveSetting(CFG.POSITION, POS_SCREEN_EDGE) end },
                },
            },
            {
                text_func = function() return T(_("Card height: %1 %"), math.floor(self:getCardHeightRatio() * 100 + 0.5)) end,
                keep_menu_open = true,
                callback = function(tm)
                    UIManager:show(SpinWidget:new({
                        title_text = _("Card height (% of screen)"),
                        value = math.floor(self:getCardHeightRatio() * 100 + 0.5),
                        value_min = 20, value_max = 70, value_step = 5, ok_text = _("Set"),
                        callback = function(spin)
                            G_reader_settings:saveSetting(CFG.CARD_HEIGHT, spin.value / 100)
                            if tm then tm:updateItems() end
                        end,
                    }))
                end,
            },
            {
                text_func = function() return T(_("Popup font size: %1"), self:getFontSize()) end,
                keep_menu_open = true,
                callback = function(tm)
                    local cur, idx = self:getFontSize(), 4
                    for i, v in ipairs(FONT_SIZES) do if v == cur then idx = i break end end
                    UIManager:show(SpinWidget:new({
                        title_text = _("Popup font size"),
                        value_table = FONT_SIZES, value_index = idx, value_step = 1, ok_text = _("Set"),
                        callback = function(spin)
                            G_reader_settings:saveSetting(CFG.FONT_SIZE, spin.value)
                            if tm then tm:updateItems() end
                        end,
                    }))
                end,
            },
            {
                text_func = function() return T(_("Popup border thickness: %1"), self:getBorderThickness()) end,
                keep_menu_open = true,
                callback = function(tm)
                    UIManager:show(SpinWidget:new({
                        title_text = _("Popup border thickness"),
                        value = self:getBorderThickness(), value_min = 0, value_max = 10, value_step = 1, ok_text = _("Set"),
                        callback = function(spin)
                            G_reader_settings:saveSetting(CFG.BORDER_THICKNESS, spin.value)
                            if tm then tm:updateItems() end
                        end,
                    }))
                end,
            },
            {
                text_func = function() return T(_("Popup border darkness: %1 %"), math.floor(self:getBorderDarkness() * 100 + 0.5)) end,
                keep_menu_open = true,
                callback = function(tm)
                    UIManager:show(SpinWidget:new({
                        title_text = _("Popup border darkness"),
                        value = self:getBorderDarkness(), value_min = 0.0, value_max = 1.0, value_step = 0.1, precision = "%.1f", ok_text = _("Set"),
                        callback = function(spin)
                            G_reader_settings:saveSetting(CFG.BORDER_DARKNESS, spin.value)
                            if tm then tm:updateItems() end
                        end,
                    }))
                end,
                separator = true,
            },
            {
                text = _("Buttons shown in preview"),
                sub_item_table_func = function() return self:genButtonsMenu() end,
            },
            {
                text = _("Show original text header"),
                checked_func = function() return self:showHeader() end,
                callback = function() G_reader_settings:saveSetting(CFG.SHOW_HEADER, not self:showHeader()) end,
            },
        },
    }
end

return FloatingTranslate