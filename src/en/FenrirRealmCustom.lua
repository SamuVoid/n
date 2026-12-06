-- {"id":792461085,"ver":"0.3.0","libVer":"1.0.0","author":"Custom repository"}
-- Public catalogue/chapter metadata API and normal public reader HTML. No challenge bypass.
local base='https://fenrirealm.com/'
local function relative(u) return (u:gsub('^https://fenrirealm%.com/',''):gsub('^/','')) end
local function absolute(u)
    if u:match('^https?://') then return u end
    if u:match('^//') then return 'https:'..u end
    return base..relative(u)
end
local function slugOf(u)
    local s=relative(u):match('^series/([%w_%%%-]+)')
    if not s then s=u:match('^([%w_%%%-]+)$') end
    if not s then error('Invalid Fenrir Realm novel link') end
    return s
end
local function encode(s) return (s:gsub('[^%w%-%._~]',function(c) return string.format('%%%02X',c:byte()) end)) end
local function val(e,a) if not e then return '' end; if a then return e:attr(a) end; return e:text() end
local function str(v) if type(v)=='string' then return v end; if type(v)=='number' then return tostring(v) end; return '' end
-- Small strict JSON decoder, independent of optional Shosetsu JSON libraries.
local function decode(s)
    local i=1
    local function ws() local _,j=s:find('^%s*',i); i=j+1 end
    local function fail() error('Fenrir Realm: invalid JSON at byte '..i) end
    local function take(c) ws(); if s:sub(i,i)~=c then fail() end; i=i+1 end
    local function utf(n)
        if n<128 then return string.char(n) elseif n<2048 then return string.char(192+math.floor(n/64),128+n%64) elseif n<65536 then return string.char(224+math.floor(n/4096),128+math.floor(n/64)%64,128+n%64) end
        return string.char(240+math.floor(n/262144),128+math.floor(n/4096)%64,128+math.floor(n/64)%64,128+n%64)
    end
    local function quoted()
        take('"'); local out={}; local esc={['"']='"',['\\']='\\',['/']='/',b='\b',f='\f',n='\n',r='\r',t='\t'}
        while i<=#s do
            local c=s:sub(i,i); i=i+1
            if c=='"' then return table.concat(out) end
            if c=='\\' then
                c=s:sub(i,i); i=i+1
                if c=='u' then
                    local n=tonumber(s:sub(i,i+3),16); if not n then fail() end; i=i+4
                    if n>=0xd800 and n<=0xdbff then
                        if s:sub(i,i+1)~='\\u' then fail() end
                        local l=tonumber(s:sub(i+2,i+5),16); if not l or l<0xdc00 or l>0xdfff then fail() end
                        n=0x10000+(n-0xd800)*1024+l-0xdc00; i=i+6
                    end
                    out[#out+1]=utf(n)
                else if not esc[c] then fail() end; out[#out+1]=esc[c] end
            else out[#out+1]=c end
        end
        fail()
    end
    local parse
    parse=function()
        ws(); local c=s:sub(i,i)
        if c=='"' then return quoted() end
        if c=='{' or c=='[' then
            i=i+1; local t={}; local stop=c=='{' and '}' or ']'; ws()
            if s:sub(i,i)==stop then i=i+1; return t end
            while true do
                if c=='{' then local k=quoted(); take(':'); t[k]=parse() else t[#t+1]=parse() end
                ws(); if s:sub(i,i)==stop then i=i+1; return t end; take(',')
            end
        end
        if s:sub(i,i+3)=='true' then i=i+4; return true end
        if s:sub(i,i+4)=='false' then i=i+5; return false end
        if s:sub(i,i+3)=='null' then i=i+4; return false end
        local n=s:match('^%-?%d+%.?%d*[eE]?[+-]?%d*',i)
        if n and tonumber(n) then i=i+#n; return tonumber(n) end
        fail()
    end
    local result=parse(); ws(); if i<=#s then fail() end; return result
end
local function request(url,accept)
    if not url:match('^https://fenrirealm%.com/') then error('Unexpected Fenrir Realm URL') end
    local client=HttpClientBuilder():cookieJar(CookieJar()):build()
    local req=RequestBuilder():url(url):header('Accept',accept):build()
    local res=client:newCall(req):execute(); local code=res:code(); local body=res:body():string(); res:close()
    if code==403 then error('Fenrir Realm denied this request (HTTP 403). Open the publisher in a browser to check verification or access.') end
    if code==429 then error('Fenrir Realm rate limit (HTTP 429). Try again later.') end
    if code<200 or code>=300 then error('Fenrir Realm request failed (HTTP '..code..'): '..relative(url)) end
    return body
end
local function api(url) return decode(request(url,'application/json')) end
-- v2 public catalogue. Only the latest sort and page size 12 are confirmed.
local PAGE_SIZE=12
local function catalogueRows(node)
    if type(node)~='table' then return nil end
    if type(node[1])=='table' then return node end
    for _,key in ipairs({'data','series','items','results','novels','records'}) do
        if type(node[key])=='table' then
            local rows=catalogueRows(node[key]); if rows then return rows end
        end
    end
    if next(node)==nil then return node end
    return nil
end
local function imageValue(v)
    if type(v)=='table' then v=v.url or v.src or v.path or v.original or v.thumbnail end
    local u=str(v); return u~='' and absolute(u) or ''
end
local function cataloguePage(p)
    local url=base..'api/new/v2/series?page='..p..'&per_page='..PAGE_SIZE..'&sort=latest'
    local data=api(url); local rows=catalogueRows(data)
    if not rows then error('Fenrir Realm v2 catalogue: unknown response structure.') end
    local result={}; local seen={}
    for _,r in ipairs(rows) do
        if type(r)=='table' then
            local slug=str(r.slug); local title=str(r.title)
            if title=='' then title=str(r.name) end
            if title=='' then title=str(r.series_title) end
            local cover=imageValue(r.cover or r.cover_url or r.cover_image or r.cover_image_url or r.image_url or r.image or r.thumbnail or r.thumbnail_url)
            if slug:match('^[%w_%%%-]+$') and title~='' and not seen[slug] then
                seen[slug]=true; result[#result+1]={title=title,link='series/'..slug,imageURL=cover,description=str(r.description)}
            end
        end
    end
    if #rows>0 and #result==0 then error('Fenrir Realm v2 catalogue: could not locate novel title/slug fields.') end
    local meta=type(data.meta)=='table' and data.meta or (type(data.pagination)=='table' and data.pagination or data)
    if type(data.data)=='table' and data.data.last_page then meta=data.data end
    local last=tonumber(meta.last_page or meta.total_pages)
    local total=tonumber(meta.total)
    local done=(last and p>=last) or (total and p*PAGE_SIZE>=total) or #rows<PAGE_SIZE
    return result,done
end
local function novels(rows)
    local result={}
    for _,r in ipairs(rows) do result[#result+1]=Novel {title=r.title,link=r.link,imageURL=r.imageURL} end
    return result
end
local function browse(p)
    local rows=cataloguePage(p); return novels(rows)
end
-- Local title/description filtering, avoiding an unconfirmed server search parameter.
-- Fetch catalogue pages as needed until enough matches are found or the catalogue ends.
local function searchCatalogue(p,q)
    local matches={}; local seen={}; local n=1; local want=p*PAGE_SIZE
    q=q:lower()
    while #matches<want do
        local rows,done=cataloguePage(n); local added=0
        for _,r in ipairs(rows) do
            if not seen[r.link] then
                seen[r.link]=true; added=added+1
                if r.title:lower():find(q,1,true) or r.description:lower():find(q,1,true) then matches[#matches+1]=r end
            end
        end
        if done or #rows==0 then break end
        if added==0 then error('Fenrir Realm catalogue pagination repeated; search stopped.') end
        n=n+1
    end
    local result={}
    for i=(p-1)*PAGE_SIZE+1,math.min(want,#matches) do result[#result+1]=matches[i] end
    return novels(result)
end
-- Public chapter metadata API v2, confirmed by browser network capture.
-- Accept flat, enveloped, and grouped lists; keep each distinct chapter slug.
local function chapterRows(node, out)
    if type(node)~='table' then return end
    if str(node.slug)~='' and (node.number~=nil or node.index~=nil) then
        out[#out+1]=node; return
    end
    for _,v in ipairs(node) do chapterRows(v,out) end
    for _,key in ipairs({'data','chapters','items','results','groups','volumes','ungrouped','records'}) do
        if type(node[key])=='table' then chapterRows(node[key],out) end
    end
end
local function chapterEntries(slug)
    local endpoint=base..'api/new/v2/series/'..slug..'/chapters'
    local url=endpoint; local entries={}; local seen={}; local visited={}
    while url do
        if visited[url] then error('Fenrir Realm chapter pagination repeated.') end; visited[url]=true
        local data=api(url)
        if type(data)~='table' then error('Invalid Fenrir Realm chapter list.') end
        local rows={}; chapterRows(data,rows)
        local added=0
        for _,c in ipairs(rows) do
            local chapterSlug=str(c.slug)
            if chapterSlug:match('^[%w_%%%.%-]+$') and chapterSlug~='.' and chapterSlug~='..' and not seen[chapterSlug] then
                local num=str(c.number); local part=str(c.part)
                local title=str(c.title); if title=='' then title=str(c.name) end
                if title=='' then title='Chapter '..(num~='' and num or chapterSlug) end
                -- A nonzero price alone is not proof of a current lock after release.
                local locked=c.locked==true or c.is_locked==true
                if type(c.locked)=='table' then
                    local unlock=str(c.locked.unlocked_at)
                    local now=os and os.date and os.date('!%Y-%m-%dT%H:%M:%S') or ''
                    local priced=(tonumber(c.locked.price) or 0)>0
                    locked=locked or c.locked.is_locked==true or (priced and (unlock=='' or unlock:sub(1,19)>now))
                end
                if type(c.bought)=='table' and str(c.bought.bought_at)~='' then locked=false end
                if locked then title='🔒 '..title end
                -- Reader route based on returned slug; browser URL still to be verified.
                entries[#entries+1]={n=tonumber(c.index) or tonumber(num) or (#entries+1),num=tonumber(num) or 0,part=tonumber(part) or 0,seq=#entries+1,title=title,link='series/'..slug..'/'..chapterSlug}
                seen[chapterSlug]=true; added=added+1
            end
        end
        local envelope=type(data.data)=='table' and data.data or data
        local nextURL=data.next_page_url or envelope.next_page_url or (type(data.links)=='table' and data.links.next) or (type(envelope.links)=='table' and envelope.links.next)
        local meta=type(data.meta)=='table' and data.meta or (type(data.pagination)=='table' and data.pagination or envelope)
        local current=tonumber(meta.current_page or meta.page); local last=tonumber(meta.last_page or meta.total_pages)
        if type(nextURL)=='string' and nextURL~='' then
            if nextURL:sub(1,1)=='?' then nextURL=endpoint..nextURL else nextURL=absolute(nextURL) end
            if nextURL:sub(1,#endpoint+1)~=endpoint..'?' then error('Unexpected chapter-list next-page URL.') end
            url=nextURL
        elseif current and last and current<last then url=endpoint..'?page='..(current+1)
        else url=nil end
        if url and added==0 then error('Chapter pagination returned no new chapters.') end
    end
    if #entries==0 then error('Fenrir Realm v2: no chapters found; check the chapter JSON envelope.') end
    table.sort(entries,function(a,b)
        if a.n~=b.n then return a.n<b.n end
        if a.num~=b.num then return a.num<b.num end
        if a.part~=b.part then return a.part<b.part end
        return a.seq<b.seq
    end)
    return entries
end
local function parseNovel(url,loadChapters)
    local slug=slugOf(url); local doc=GETDocument(base..'series/'..slug)
    local title=val(doc:selectFirst('h1')); if title=='' then error('Fenrir Realm novel title not found.') end
    local cover=val(doc:selectFirst('meta[property=og:image]'),'content')
    if cover=='' then cover=val(doc:selectFirst('main img'),'abs:src') end
    local description=val(doc:selectFirst('meta[property=og:description]'),'content')
    if description=='' then description=val(doc:selectFirst('main .prose, [itemprop=description]')) end
    local info=NovelInfo {title=title,imageURL=cover~='' and absolute(cover) or '',description=description}
    if loadChapters then
        local chapters={}
        for i,e in ipairs(chapterEntries(slug)) do local c=NovelChapter {title=e.title,link=e.link}; c:setOrder(i); chapters[i]=c end
        info:setChapters(AsList(chapters))
    end
    return info
end
local function getPassage(url)
    local html=request(absolute(url),'text/html'); local doc=Document(html)
    local body=doc:selectFirst('#reader-area')
    if not body or body:select('p'):size()==0 then
        error('No public chapter text in the normal response. The chapter may be premium or require browser verification. Check it on Fenrir Realm.')
    end
    local text=body:text():lower()
    if text:find('verifying access',1,true) or text:find('captcha challenge',1,true) or text:find('unlock this chapter',1,true) or text:find('purchase this chapter',1,true) then
        error('Fenrir Realm requires verification or purchase for this chapter. Use the publisher website.')
    end
    return pageOfElem(body,true)
end
local function page(data) return tonumber(data and data[PAGE_INDEX or 1]) or 1 end
return {
    id=792461085,name='Fenrir Realm (Custom)',baseURL=base,imageURL=base..'favicon.ico',chapterType=ChapterType.HTML,
    shrinkURL=relative,expandURL=absolute,startIndex=1,
    listings={Listing('Latest',true,function(data) return browse(page(data)) end)},
    hasSearch=true,isSearchIncrementing=true,
    search=function(data)
        local q=tostring(data[QUERY] or '')
        if q:match('^https://fenrirealm%.com/series/[%w_%%%-]+/?$') then
            if page(data)>1 then return {} end
            local slug=slugOf(q); local doc=GETDocument(base..'series/'..slug); local title=val(doc:selectFirst('h1'))
            if title=='' then error('Fenrir Realm title not found.') end
            return {Novel {title=title,link='series/'..slug,imageURL=val(doc:selectFirst('meta[property=og:image]'),'content')}}
        end
        return searchCatalogue(page(data),q)
    end,parseNovel=parseNovel,getPassage=getPassage
}
