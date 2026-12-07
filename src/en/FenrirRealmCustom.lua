-- {"id":792461085,"ver":"0.6.0","libVer":"1.0.6","author":"Capthehacker99; custom patch","repo":"https://github.com/SamuVoid/n","dep":[]}
-- Based on FenrirTranslations.lua v1.0.14 by Capthehacker99. GPL-3.0.
-- Upstream: https://github.com/capthehacker99/ShosetLazyExtensions
-- Modified 2026-12-07: stable novel identities, canonical chapter deduplication and reader diagnostics; see LICENSE-Fenrir.txt.
local dkjson = Require("dkjson")
--- Identification number of the extension.
--- Should be unique. Should be consistent in all references.
---
--- Required.
---
--- @type int
local id = 792461085

--- Name of extension to display to the user.
--- Should match index.
---
--- Required.
---
--- @type string
local name = "Fenrir Realm (Custom)"

--- Base URL of the extension. Used to open web view in Shosetsu.
---
--- Required.
---
--- @type string
local baseURL = "https://fenrirealm.com/"

--- URL of the logo.
---
--- Optional, Default is empty.
---
--- @type string
local imageURL = "https://fenrirealm.com/img/logo/fenrir-logo.png"
--- ChapterType provided by the extension.
---
--- Optional, Default is STRING. But please do HTML.
---
--- @type ChapterType
local chapterType = ChapterType.HTML

--- Index that pages start with. For example, the first page of search is index 1.
---
--- Optional, Default is 1.
---
--- @type number
local startIndex = 1

--- Shrink the website url down. This is for space saving purposes.
---
--- Required.
---
--- @param url string Full URL to shrink.
--- @param _ int Either KEY_CHAPTER_URL or KEY_NOVEL_URL.
--- @return string Shrunk URL.
local function shrinkURL(url, _)
    return url:gsub(".-fenrirealm.com/", "")
end

--- Expand a given URL.
---
--- Required.
---
--- @param url string Shrunk URL to expand.
--- @param _ int Either KEY_CHAPTER_URL or KEY_NOVEL_URL.
--- @return string Full URL.
local function expandURL(url, _)
    return baseURL .. url
end

local function attribContains(attrib, substr)
    return function(element)
        local className = element:attr(attrib)
        return className ~= nil and className:find(substr) ~= nil
    end
end

--- Get a chapter passage based on its chapterURL.
---
--- Required.
---
--- @param chapterURL string The chapters shrunken URL.
--- @return string Strings in lua are byte arrays. If you are not outputting strings/html you can return a binary stream.
-- Accept both the older web-reader links and the current API links.
local function chapterAPIURL(link)
    if type(link) ~= "string" then error("Fenrir Realm: invalid chapter URL") end
    local relative = link:gsub("^https://fenrirealm%.com/", ""):gsub("^/", "")
    relative = relative:gsub("[?#].*$", "")
    relative = relative:gsub("^api/new/v2/", "")
    if not relative:match("^series/[^/]+/[^/]+/?$") then
        error("Fenrir Realm: unexpected saved chapter URL. Refresh the novel chapter list.")
    end
    return baseURL .. "api/new/v2/" .. relative:gsub("/$", "")
end

-- Only report expected field types and lengths, never response bodies,
-- credentials, cookies, or verification tokens.
local function contentShape(obj)
    if type(obj) ~= "table" then return "response=" .. type(obj) end
    local function kind(v)
        if type(v) == "string" then return "string(" .. #v .. " bytes)" end
        return type(v)
    end
    local fields = {"content", "data", "chapter", "content_format", "content_cid",
        "content_scheme", "locked", "message", "error", "word_count", "verification", "captcha"}
    local out = {}
    for _, k in ipairs(fields) do
        if obj[k] ~= nil then out[#out+1] = k .. "=" .. kind(obj[k]) end
    end
    if type(obj.data) == "table" then out[#out+1] = "data.content=" .. kind(obj.data.content) end
    if type(obj.chapter) == "table" then out[#out+1] = "chapter.content=" .. kind(obj.chapter.content) end
    if type(obj.locked) == "table" and type(obj.locked.price) == "number" then
        out[#out+1] = "price=" .. tostring(obj.locked.price)
    end
    return #out > 0 and table.concat(out, ", ") or "no recognized chapter fields"
end

local function getPassage(chapterURL)
    local url = chapterAPIURL(chapterURL)
    local ok, obj = pcall(dkjson.GET, url)
    if not ok then
        -- Do not include an arbitrary error body which might contain sensitive data.
        local status = tostring(obj):match("[Hh][Tt][Tt][Pp][^%d]*(%d%d%d)")
        error("Fenrir Realm v0.6.0: chapter request failed" .. (status and " (HTTP " .. status .. ")" or "") .. "; URL=" .. url)
    end
    local content = type(obj) == "table" and obj.content or nil
    if (type(content) ~= "string" or not content:find("%S")) and type(obj) == "table" and type(obj.data) == "table" then
        content = obj.data.content
    end
    if (type(content) ~= "string" or not content:find("%S")) and type(obj) == "table" and type(obj.chapter) == "table" then
        content = obj.chapter.content
    end
    if type(content) ~= "string" or not content:find("%S") then
        local webURL = url:gsub("/api/new/v2/", "/")
        error("Fenrir Realm v0.6.0: API returned no readable chapter text. Check the chapter in WebView and complete any normal verification there. URL=" .. webURL .. "; " .. contentShape(obj))
    end
    -- Keep upstream's HTML rendering behavior; no challenge or access bypass.
    local htmlElement = Document(content)
    htmlElement:select('[aria-hidden="true"]'):remove()
    return pageOfElem(htmlElement, true)
end

local b='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/' -- base64
-- encoding
local function b64enc(data)
    return ((data:gsub('.', function(x) 
        local r,b='',x:byte()
        for i=8,1,-1 do r=r..(b%2^i-b%2^(i-1)>0 and '1' or '0') end
        return r;
    end)..'0000'):gsub('%d%d%d?%d?%d?%d?', function(x)
        if (#x < 6) then return '' end
        local c=0
        for i=1,6 do c=c+(x:sub(i,i)=='1' and 2^(6-i) or 0) end
        return b:sub(c+1,c+1)
    end)..({ '', '==', '=' })[#data%3+1])
end

-- decoding
local function b64dec(data)
    data = string.gsub(data, '[^'..b..'=]', '')
    return (data:gsub('.', function(x)
        if (x == '=') then return '' end
        local r,f='',(b:find(x)-1)
        for i=6,1,-1 do r=r..(f%2^i-f%2^(i-1)>0 and '1' or '0') end
        return r;
    end):gsub('%d%d%d?%d?%d?%d?%d?%d?', function(x)
        if (#x ~= 8) then return '' end
        local c=0
        for i=1,8 do c=c+(x:sub(i,i)=='1' and 2^(8-i) or 0) end
            return string.char(c)
    end))
end

local function urlEncode(str)
    if str then
        str = str:gsub("\n", "\r\n")
        str = str:gsub("([^%w %-%_%.%~])", function(c)
            return ("%%%02X"):format(string.byte(c))
        end)
        str = str:gsub(" ", "+")
    end
    return str
end


local function canonicalNovelURL(link)
    if type(link) ~= "string" then error("Fenrir Realm: invalid novel URL") end
    local path = link:gsub("^https://fenrirealm%.com/", ""):gsub("^/", ""):gsub("[?#].*$", ""):gsub("/$", "")
    if not path:match("^series/[%w_%%%-]+$") then error("Fenrir Realm: invalid series path") end
    return path
end

local function findMetadata(obj, slug)
    if type(obj) ~= "table" then return nil end
    if obj.slug == slug and type(obj.title) == "string" then return obj end
    for _, key in ipairs({"data", "series"}) do
        local v = obj[key]
        if type(v) == "table" then
            if v.slug == slug and type(v.title) == "string" then return v end
            for _, row in ipairs(v) do
                if type(row) == "table" and row.slug == slug and type(row.title) == "string" then return row end
            end
        end
    end
    return nil
end

local function getNovelMetadata(novelURL, path)
    local slug = path:match("^series/(.+)$")
    -- Old saved entries can still be opened without changing their chapter keys.
    local encoded = novelURL:match("#(.+)$")
    if encoded then
        local ok, old = pcall(function() return dkjson.decode(b64dec(encoded)) end)
        if ok and type(old) == "table" and old.slug == slug then return old end
    end
    local ok, obj = pcall(dkjson.GET, expandURL("api/new/v2/" .. path))
    if ok then
        local found = findMetadata(obj, slug)
        if found then return found end
    end
    -- Fallback to the already used public catalogue search.
    local query = urlEncode((slug:gsub("%-", " ")))
    local okSearch, result = pcall(dkjson.GET, expandURL("api/new/v2/series?page=1&per_page=25&status=any&order=latest&search=" .. query))
    if okSearch then
        local found = findMetadata(result, slug)
        if found then return found end
    end
    -- Do not fail a valid chapter list just because novel metadata is unavailable.
    return {slug=slug, title=(slug:gsub("%-", " ")), tags={}, genres={}}
end

--- Load info on a novel.
---
--- Required.
---
--- @param novelURL string shrunken novel url.
--- @return NovelInfo
local function parseNovel(novelURL)
    --- Novel page, extract info from it.
    local raw_url = canonicalNovelURL(novelURL)
    local data = getNovelMetadata(novelURL, raw_url)
    local chapter_data = dkjson.GET(expandURL("api/new/v2/" .. raw_url .. "/chapters"))
    local chapters = {}
    -- Keep all advertised chapters in the list. The publisher's normal API
    -- determines whether the chapter is readable when it is opened.
    -- A positive price is a warning, not a reason to drop a chapter.
    local rows = chapter_data
    if type(rows.data) == "table" then rows = rows.data end
    if type(rows.chapters) == "table" then rows = rows.chapters end
    local entries, seen = {}, {}
    for _, v in pairs(rows) do
        if type(v) == "table" and (v.slug or v.number) and (v.name or v.title) then
            local slug = tostring(v.slug ~= "" and v.slug or v.number or "")
            local link = "api/new/v2/" .. raw_url .. "/" .. slug
            if slug ~= "" and not slug:find("[/#?]") and not seen[link] then
                seen[link] = true
                local title = v.name or v.title
                if v.locked == true or (type(v.locked) == "table" and (tonumber(v.locked.price) or 0) > 0) then
                    title = "[May require purchase] " .. title
                end
                entries[#entries+1] = { order = tonumber(v.index) or tonumber(v.number) or 0,
                    title = title, link = link }
            end
        end
    end
    table.sort(entries, function(a,b)
        if a.order == b.order then return a.link < b.link end
        return a.order < b.order
    end)
    for _, v in ipairs(entries) do
        chapters[#chapters+1] = NovelChapter(v)
    end
    local tags = {}
    for _, v in next, data.tags or data.genres or {} do
        table.insert(tags, v.name)
    end
    local genres = {}
    for _, v in next, data.genres or {} do
        table.insert(genres, v.name)
    end
    return NovelInfo({
        title = data.title,
        imageURL = data.cover and expandURL(shrinkURL(data.cover)) or imageURL,
        description = data.description,
        alternativeTitles = data.alt_title and { data.alt_title } or nil,
        tags = tags,
        generes = genres,
        user = data.user and data.user.name or nil,
        chapters = chapters
    })
end

local function getListing(data)
    local page = data[PAGE]
    local data = dkjson.GET(expandURL("api/new/v2/series?page=" .. page .. "&per_page=25&status=any&order=latest"))
    local chapters, seen = {}, {}
    for _, v in next, data.data do
        if type(v.slug) == "string" and v.slug ~= "" and not seen[v.slug] then
        seen[v.slug] = true
        table.insert(chapters, Novel {
            title = v.title,
            link = "series/" .. v.slug,
            imageURL = v.cover and expandURL(shrinkURL(v.cover)) or imageURL,
            alternativeTitles = v.alt_title and { v.alt_title } or nil,
            description = v.description
        })
        end
    end
    return chapters
end


local function search(data)
    local query = data[QUERY]
    local page = data[PAGE]
    local data = dkjson.GET(expandURL("api/new/v2/series?page=" .. page .. "&per_page=25&status=any&order=latest&search=" .. urlEncode(query)))
    local chapters, seen = {}, {}
    for _, v in next, data.data do
        if type(v.slug) == "string" and v.slug ~= "" and not seen[v.slug] then
        seen[v.slug] = true
        table.insert(chapters, Novel {
            title = v.title,
            link = "series/" .. v.slug,
            imageURL = v.cover and expandURL(shrinkURL(v.cover)) or imageURL,
            alternativeTitles = v.alt_title and { v.alt_title } or nil,
            description = v.description
        })
        end
    end
    return chapters
end

-- Return all properties in a lua table.
return {
    -- Required
    id = id,
    name = name,
    baseURL = baseURL,
    listings = {
        Listing("Default", true, getListing)
    }, -- Must have at least one listing
    getPassage = getPassage,
    parseNovel = parseNovel,
    shrinkURL = shrinkURL,
    expandURL = expandURL,
    hasSearch = true,
    isSearchIncrementing = true,
    search = search,
    imageURL = imageURL,
    chapterType = chapterType,
    startIndex = startIndex,
}
