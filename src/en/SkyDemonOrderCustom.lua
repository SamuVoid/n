-- {"id":792461083,"ver":"0.4.0","libVer":"1.0.0","author":"Custom repository"}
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
local function catalogue(page, query, records)
    page = tonumber(page) or 1
    if page < 1 then page = 1 end
    local doc = GETDocument(base .. "projects?pg=" .. page)
    -- The public catalogue reports 24 items per page.
    local first, last, total = doc:text():match("Showing%s+([%d,]+)%s+to%s+([%d,]+)%s+of%s+([%d,]+)%s+results")
    if total then
        local n = tonumber((total:gsub(",", "")))
        local start = tonumber((first:gsub(",", "")))
        if n and ((page - 1) * 24 >= n or (page > 1 and start == 1)) then return {}, false end
    end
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
        local item = {title = title, link = path, imageURL = cover ~= "" and absolute(cover) or ""}
        if records then return item end
        return Novel(item)
    end)
    if #result == 0 and not query and page == 1 then error("No projects found in public HTML. Check the website in WebView; the catalogue may require JavaScript.") end
    local more = #result > 0
    if total then
        more = tonumber((last:gsub(",", ""))) < tonumber((total:gsub(",", "")))
    end
    return result, more
end
local function listing(data)
    local key = PAGE_INDEX or 1
    local page = tonumber(data and data[key]) or 1
    local novels = catalogue(page, nil)
    return novels
end
local function searchCatalogue(query)
    local all, seen = {}, {}
    -- Search all catalogue pages, not only the first. Safety cap prevents loops.
    for page = 1, 50 do
        local novels, more = catalogue(page, nil, true)
        local added = 0
        for _, novel in ipairs(novels) do
            local link = novel.link
            if not seen[link] then
                seen[link] = true
                added = added + 1
                if novel.title:lower():find(query:lower(), 1, true) then
                    all[#all + 1] = Novel(novel)
                end
            end
        end
        if not more or added == 0 then break end
    end
    return all
end
-- Normal guest-session Livewire chapter listing. No user credentials are stored.
local function jsonQuote(s)
    local escapes = {['"']='\\"', ['\\']='\\\\', ['\b']='\\b', ['\f']='\\f', ['\n']='\\n', ['\r']='\\r', ['\t']='\\t'}
    return '"' .. tostring(s):gsub('[%z\1-\31\\"]', function(c)
        return escapes[c] or string.format('\\u%04x', c:byte())
    end) .. '"'
end
local function utf8char(n)
    if n < 128 then return string.char(n) end
    if n < 2048 then return string.char(192+math.floor(n/64),128+n%64) end
    if n < 65536 then return string.char(224+math.floor(n/4096),128+math.floor(n/64)%64,128+n%64) end
    return string.char(240+math.floor(n/262144),128+math.floor(n/4096)%64,128+math.floor(n/64)%64,128+n%64)
end
-- Read one JSON string field, preserving the server-issued snapshot exactly.
local function jsonField(s, key)
    local i = s:match('"' .. key .. '"%s*:%s*()"')
    if not i then return nil end
    i=i+1
    local out={}
    local escapes={['"']='"',['\\']='\\',['/']='/',b='\b',f='\f',n='\n',r='\r',t='\t'}
    while i<=#s do
        local c=s:sub(i,i)
        if c=='"' then return table.concat(out) end
        if c=='\\' then
            i=i+1; c=s:sub(i,i)
            if c=='u' then
                local n=tonumber(s:sub(i+1,i+4),16)
                if not n then error('Invalid JSON Unicode escape') end
                i=i+4
                if n>=0xd800 and n<=0xdbff and s:sub(i+1,i+2)=='\\u' then
                    local low=tonumber(s:sub(i+3,i+6),16)
                    if low and low>=0xdc00 and low<=0xdfff then n=0x10000+(n-0xd800)*1024+low-0xdc00; i=i+6 end
                end
                out[#out+1]=utf8char(n)
            else
                if not escapes[c] then error('Invalid JSON escape') end
                out[#out+1]=escapes[c]
            end
        else out[#out+1]=c end
        i=i+1
    end
    error('Incomplete JSON string')
end
local function chapterNumber(path, href)
    local prefix=path..'/'
    if href:sub(1,#prefix)~=prefix then return nil end
    local tail=href:sub(#prefix+1)
    if tail:find('/',1,true) then return nil end
    return tonumber(tail:match('^(%d+)%-') or tail:match('^(%d+)$'))
end
local function responseText(client, req)
    local res=client:newCall(req):execute()
    local code=res:code()
    local body=res:body():string()
    res:close()
    if code<200 or code>=300 then error('Sky Demon Order request failed (HTTP '..code..'). No chapter list was replaced.') end
    return body
end
local function findComponent(doc)
    local component
    mapNotNil(doc:select('[wire:snapshot]'),function(el)
        local snap=el:attr('wire:snapshot')
        if el:attr('wire:name')=='project.chapter-list' or snap:find('"name"%s*:%s*"project%.chapter%-list"') then component=el end
        return nil
    end)
    return component
end
local function nextControl(doc,page)
    local chosen, nextAction, best
    mapNotNil(doc:select('button, a'),function(el)
        if el:hasAttr('disabled') or el:attr('aria-disabled')=='true' then return nil end
        local action=el:attr('wire:click')
        if action=='' then action=el:attr('wire:click.prevent') end
        local method,num,pager=action:match("^%s*(gotoPage)%s*%(%s*(%d+)%s*,%s*['\"]([%w_]+)['\"]%s*%)%s*$")
        if not method then method,num,pager=action:match("^%s*(setPage)%s*%(%s*(%d+)%s*,%s*['\"]([%w_]+)['\"]%s*%)%s*$") end
        if not method then method,num=action:match('^%s*(gotoPage)%s*%(%s*(%d+)%s*%)%s*$') end
        if method and (not pager or pager=='page') and tonumber(num)>page and (not best or tonumber(num)<best) then
            best=tonumber(num); chosen={method=method,params='['..num..(pager and ',"page"' or '')..']',page=best}
        end
        local p=action:match("^%s*nextPage%s*%(%s*['\"]([%w_]+)['\"]%s*%)%s*$")
        if p=='page' or action:match('^%s*nextPage%s*%(%s*%)%s*$') then
            nextAction={method='nextPage',params=p and '["page"]' or '[]',page=page+1}
        end
        return nil
    end)
    if chosen and chosen.page==page+1 then return chosen end
    return nextAction or chosen
end
local function collectEntries(root,path,entries,seen)
    local added=0
    mapNotNil(root:select('a[href]'),function(a)
        local href=clean(a:attr('href'))
        local n=chapterNumber(path,href)
        if n and not seen[href] then
            local title=a:text()
            if title=='' then title='Chapter '..n end
            seen[href]=true
            entries[#entries+1]={number=n,title=title,link=href}
            added=added+1
        end
        return nil
    end)
    return added
end
local function livewireChapterList(path)
    -- Use a fresh cookie jar for the site's own anonymous session only.
    local client=HttpClientBuilder():cookieJar(CookieJar()):build()
    local url=absolute(path)
    local req=RequestBuilder():url(url):header('Accept','text/html'):build()
    local doc=Document(responseText(client,req))
    local component=findComponent(doc)
    if not component then error('Chapter-list component not found in initial page.') end
    local snap=component:attr('wire:snapshot')
    local csrf=val(doc:selectFirst('meta[name=csrf-token]'),'content')
    if csrf=='' then csrf=val(doc:selectFirst('script[data-csrf]'),'data-csrf') end
    local endpoint=val(doc:selectFirst('script[data-update-uri]'),'data-update-uri')
    if endpoint=='' then endpoint='/livewire-0c52561f/update' end
    local endpointURL=absolute(endpoint)
    if not endpointURL:match('^https://skydemonorder%.com/livewire[%w%-]*/update$') then error('Unexpected Livewire endpoint') end
    if csrf=='' or snap=='' then error('Missing public session token or chapter-list snapshot') end
    local function call(method,params)
        local payload='{"_token":'..jsonQuote(csrf)..',"components":[{"snapshot":'..jsonQuote(snap)..',"updates":{},"calls":[{"path":"","method":'..jsonQuote(method)..',"params":'..params..'}]}]}'
        local post=RequestBuilder():url(endpointURL):header('Accept','application/json'):header('X-Livewire','true'):header('Origin','https://skydemonorder.com'):header('Referer',url):post(RequestBody(payload,MediaType('application/json'))):build()
        local raw=responseText(client,post)
        local html=jsonField(raw,'html')
        local updated=jsonField(raw,'snapshot')
        if not html or not updated then error('Livewire response missing chapter-list HTML or snapshot') end
        snap=updated
        return Document(html)
    end
    local root=component
    if not component:selectFirst('[data-chapter-list]') and not component:hasAttr('data-chapter-list') then
        local lazy=component:attr('x-intersect')..' '..component:attr('x-init')..' '..component:attr('x-intersect.once')
        local arg=lazy:match("__lazyLoad%s*%(%s*'([^']+)'%s*%)") or lazy:match('__lazyLoad%s*%(%s*"([^"]+)"%s*%)')
        if not arg then
            arg=component:outerHtml():match("__lazyLoad%s*%(%s*'([^']+)'%s*%)")
        end
        if not arg then error('Public chapter-list lazy-load action not found') end
        root=call('__lazyLoad','['..jsonQuote(arg)..']')
    end
    local entries,seen={},{}
    local page=1
    while true do
        if collectEntries(root,path,entries,seen)==0 then error('Chapter-list page '..page..' returned no new chapters. Stopping rather than silently truncating.') end
        local action=nextControl(root,page)
        if not action then break end
        if action.page~=page+1 then error('Unexpected chapter-list pagination gap at page '..page) end
        if type(delay)=='function' then delay(250) end
        root=call(action.method,action.params)
        page=action.page
    end
    -- If the landing page advertises a later chapter than we found, fail loudly.
    local advertised=0
    mapNotNil(doc:select('a[href]'),function(a)
        local n=chapterNumber(path,clean(a:attr('href')))
        if n and n>advertised then advertised=n end
        return nil
    end)
    table.sort(entries,function(a,b) if a.number==b.number then return a.link<b.link end return a.number<b.number end)
    if #entries==0 or entries[#entries].number<advertised then error('Chapter-list pagination ended before the latest advertised chapter. Please report this novel URL.') end
    return entries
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
        local entries = livewireChapterList(path)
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
    local locked = false
    mapNotNil(doc:select("h2, h3"), function(h)
        if h:text():lower():find("ready for more", 1, true) then locked = true end
        return nil
    end)
    if locked then error("This chapter is locked. Please use the publisher website to unlock it.") end
    local body = doc:selectFirst("#chapter-body, [itemprop=articleBody], #chapter-content, .chapter-content, .chapter-body, .reading-content, main div.prose.max-w-none, article .prose, main .prose")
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
    startIndex=1,
    listings={Listing("Projects", true, listing)},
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
        return searchCatalogue(q)
    end,
    parseNovel=parseNovel, getPassage=getPassage
}
