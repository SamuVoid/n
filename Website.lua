-- {"id":792461084,"ver":"0.1.0","libVer":"1.0.0","author":"Custom repository"}
-- Copy to src/en/NEWNAME.lua. Change ID both here and below. Inspect site HTML.
local base = "https://example.com/"
local config = {
    name="Example source", catalogue="novels/", card="a.novel-link",
    title="h1", cover="img.cover", synopsis=".description",
    chapter="a.chapter-link", content=".chapter-content"
}
local function text(e) return e and e:text() or "" end
return {
    id=792461084, name=config.name, baseURL=base, imageURL=base.."favicon.ico",
    chapterType=ChapterType.HTML, hasSearch=false,
    listings={Listing("Novels", false, function()
        local doc=GETDocument(base..config.catalogue)
        return mapNotNil(doc:select(config.card), function(a)
            local url=a:attr("abs:href")
            if url=="" or text(a)=="" then return nil end
            return Novel {title=text(a), link=url}
        end)
    end)},
    parseNovel=function(url, loadChapters)
        local doc=GETDocument(url)
        local cover=doc:selectFirst(config.cover)
        local info=NovelInfo {title=text(doc:selectFirst(config.title)), imageURL=cover and cover:attr("abs:src") or "", description=text(doc:selectFirst(config.synopsis))}
        if loadChapters then
            local chapters=mapNotNil(doc:select(config.chapter), function(a)
                local href=a:attr("abs:href")
                if href=="" then return nil end
                return NovelChapter {title=text(a), link=href}
            end)
            -- Adapt if the website lists newest first.
            for i,c in ipairs(chapters) do c:setOrder(i) end
            info:setChapters(AsList(chapters))
        end
        return info
    end,
    getPassage=function(url)
        local body=GETDocument(url):selectFirst(config.content)
        if not body then error("Chapter content not found") end
        return pageOfElem(body,true)
    end
}
