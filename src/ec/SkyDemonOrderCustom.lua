-- {"id":792461083,"ver":"0.1.0","libVer":"1.0.0","author":"Custom repository"}
-- Experimental adapter for public Sky Demon Order pages.
local base = "https://skydemonorder.com/"
local name = "Sky Demon Order (Custom)"
local function relative(u)
    return (u:gsub("^https?://skydemonorder%.com/", ""):gsub("^/", ""))
end
local function absolute(u)
    if u:match("^https?://") then return u end
    if u:match("^//") then return "https:" .. u end
    return base .. relative(u)
end
local function val(el, attr)
    if not el then return "" end
    if attr then return el:attr(attr) end
    return el:text()
end
local function clean(u)
    return (relative(u):gsub("[?#].*$", ""):gsub("/$", ""))
end
local function catalogue(query)
    local doc = GETDocument(base .. "projects")
    local seen = {}
    local result = mapNotNil(doc:select("a[href]"), function(a)
        local path = clean(a:attr("href"))
        if not path:match("^projects/[%w_%%%-]+$") or seen[path] then return nil end
        local heading = a:selectFirst("h3, h2")
        local title = val(heading)
        if title == "" then title = a:text() end
        if title == "" then return nil end
        if query and not title:lower():find(query:lower(), 1, true) then return nil end
        seen[path] = true
        local img = a:selectFirst("img")
        local cover = val(img, "abs:src")
        if cover == "" then cover = val(img, "src") end
        return Novel {title = title, link = path, imageURL = cover ~= "" and absolute(cover) or ""}
    end)
    if #result == 0 and not query then error("No projects found in public HTML. Check the website in WebView; the catalogue may require JavaScript.") end
    return result
end
local function parseNovel(url, loadChapters)
    local path = clean(url)
    local doc = GETDocument(absolute(path))
    local title = val(doc:selectFirst("h1"))
    if title == "" then error("Project title not found") end
    local cover = val(doc:selectFirst("meta[property=og:image]"), "content")
    if cover == "" then cover = val(doc:selectFirst("main img"), "abs:src") end
    local description = val(doc:selectFirst("meta[property=og:description]"), "content")
    if description == "" then description = val(doc:selectFirst("main .prose, main [itemprop=description]")) end
    local info = NovelInfo {title = title, imageURL = cover, description = description}
    if loadChapters then
        local seen, entries = {}, {}
        mapNotNil(doc:select("a[href]"), function(a)
            local href = clean(a:attr("href"))
            local prefix = path .. "/"
            if href:sub(1, #prefix) ~= prefix or seen[href] then return nil end
            local number = tonumber(href:sub(#prefix + 1):match("^(%d+)%-"))
            if not number then return nil end
            seen[href] = true
            local chapterTitle = a:text()
            if chapterTitle == "" then chapterTitle = "Chapter " .. number end
            entries[#entries+1] = {number=number, title=chapterTitle, link=href}
            return a
        end)
        table.sort(entries, function(a,b) return a.number < b.number end)
        if #entries == 0 then error("Chapter links are missing from public HTML; the site may load them dynamically.") end
        local chapters = {}
        for i, e in ipairs(entries) do
            local chapter = NovelChapter {title=e.title, link=e.link}
            chapter:setOrder(i)
            chapters[i] = chapter
        end
        info:setChapters(AsList(chapters))
    end
    return info
end
local function getPassage(url)
    local doc = GETDocument(absolute(url))
    -- Use only the normal public response; never request hidden or locked data.
    local body = doc:selectFirst("[itemprop=articleBody], #chapter-content, .chapter-content, .chapter-body, .reading-content, main div.prose.max-w-none, article .prose, main .prose")
    if not body or body:select("p"):size() == 0 then
        error("Readable chapter not found. Open the publisher website to check availability or sign in there.")
    end
    return pageOfElem(body, true)
end
return {
    id=792461083, name=name, baseURL=base,
    imageURL="https://skydemonorder.com/favicon.ico",
    chapterType=ChapterType.HTML,
    shrinkURL=relative, expandURL=absolute,
    listings={Listing("Projects (first page)", false, function() return catalogue(nil) end)},
    hasSearch=true, isSearchIncrementing=false,
    search=function(data)
        local q=tostring(data[QUERY] or "")
        if q:match("^https?://skydemonorder%.com/projects/[%w_%%%-]+/?$") then
            local path=clean(q)
            local doc=GETDocument(absolute(path))
            local title=val(doc:selectFirst("h1"))
            if title=="" then return {} end
            return {Novel {title=title, link=path, imageURL=val(doc:selectFirst("meta[property=og:image]"), "content")}}
        end
        return catalogue(q)
    end,
    parseNovel=parseNovel, getPassage=getPassage
}
