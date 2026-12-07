-- {"id":792461086,"ver":"0.7.0","libVer":"1.0.6","author":"Capthehacker99; custom patch","repo":"https://github.com/SamuVoid/n","dep":[]}
-- Based on FenrirTranslations.lua v1.0.14 by Capthehacker99 (GPL-3.0).
-- Upstream: https://github.com/capthehacker99/ShosetLazyExtensions
-- Changes: separate test ID, stable series identity, metadata from original catalogue, URL deduplication, explicit empty-content error.
local dkjson = Require("dkjson")
--- Identification number of the extension.
--- Should be unique. Should be consistent in all references.
---
--- Required.
---
--- @type int
local id = 792461086

--- Name of extension to display to the user.
--- Should match index.
---
--- Required.
---
--- @type string
local name = "Fenrir Realm (Clean Test)"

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
local function getPassage(chapterURL)
    local url = expandURL(chapterURL)

    --- Chapter page, extract info from it.
    local obj = dkjson.GET(url)
    if type(obj) ~= "table" or type(obj.content) ~= "string" or not obj.content:find("%S") then
        error("Fenrir Realm: API returned no chapter text. Use the normal website reader to check access. This extension cannot complete chapter-specific verification.")
    end
    local htmlElement = Document(obj.content)
    htmlElement:select("[aria-hidden=\"true\"]"):remove()   
    return pageOfElem(htmlElement, true)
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

local metadataCache = {}
local function remember(v)
    if type(v) == "table" and type(v.slug) == "string" and v.slug ~= "" and type(v.title) == "string" and v.title ~= "" then
        metadataCache[v.slug] = v
        return true
    end
    return false
end

local function lookupMetadata(slug)
    if metadataCache[slug] then return metadataCache[slug] end
    -- Same search endpoint and data shape used by upstream; never use the site title as a novel title.
    local query = urlEncode((slug:gsub("%-", " ")))
    local result = dkjson.GET(expandURL("api/new/v2/series?page=1&per_page=25&status=any&order=latest&search=" .. query))
    if type(result) == "table" and type(result.data) == "table" then
        for _, v in pairs(result.data) do remember(v) end
    end
    if not metadataCache[slug] then
        error("Fenrir Realm: novel metadata unavailable. Search for the novel again before opening it.")
    end
    return metadataCache[slug]
end

local function parseNovel(novelURL)
    local raw_url = novelURL:gsub("^https://fenrirealm%.com/", ""):gsub("^/", ""):gsub("[?#].*$", ""):gsub("/$", "")
    local slug = raw_url:match("^series/([%w_%%%-]+)$")
    if not slug then error("Fenrir Realm: invalid series URL") end
    local data = lookupMetadata(slug)
    local chapter_data = dkjson.GET(expandURL("api/new/v2/series/" .. slug .. "/chapters"))
    local chapters, seen = {}, {}
    -- Retain upstream's free-chapter filter; skip duplicate URL keys.
    for _, v in pairs(chapter_data) do
        if type(v) == "table" and (not v.locked or (type(v.locked) == "table" and tonumber(v.locked.price) == 0)) then
            local chapterSlug = v.slug
            if chapterSlug == nil or chapterSlug == "" then chapterSlug = v.number end
            if type(chapterSlug) == "string" or type(chapterSlug) == "number" then
                chapterSlug = tostring(chapterSlug)
                if chapterSlug ~= "" and not chapterSlug:find("[/#?]") then
                    local link = "api/new/v2/" .. raw_url .. "/" .. chapterSlug
                    if not seen[link] then
                        seen[link] = true
                        table.insert(chapters, NovelChapter {
                            order = tonumber(v.index) or tonumber(v.number) or 0,
                            title = v.name or v.title or ("Chapter " .. chapterSlug),
                            link = link
                        })
                    end
                end
            end
        end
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
        if remember(v) and not seen[v.slug] then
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
        if remember(v) and not seen[v.slug] then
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
