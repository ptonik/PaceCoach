-- Corner IDs always refer to PaceCoach's own geometry. Section names
-- are display-only: no renumbering, no changes to targets or history.
local Names = {}

local accents = { ['ą']='a',['ć']='c',['ę']='e',['ł']='l',['ń']='n',['ó']='o',['ś']='s',['ź']='z',['ż']='z',
  ['Ą']='a',['Ć']='c',['Ę']='e',['Ł']='l',['Ń']='n',['Ó']='o',['Ś']='s',['Ź']='z',['Ż']='z',
  ['ö']='o',['ä']='a',['ü']='u',['ß']='ss',['Ö']='o',['Ä']='a',['Ü']='u' }
local function fold(s)
  return (s:lower():gsub('[\194-\223][\128-\191]',accents):gsub('[^a-z0-9]+',' '):match('^%s*(.-)%s*$'))
end

function Names.clean(value)
  if type(value)~='string' or #value>80 or value:find('[%c<>|#%%\\]') then return end
  local s=value:match('^%s*(.-)%s*$'):gsub(' +',' ')
  -- Ignore a numbered turn or sector in the data pack. Our own detector
  -- can split a long corner or combine parts of a chicane.
  local id=fold(s)
  if #id<2 or id=='unknown' or id=='unnamed' or id=='straight' or id=='start finish' or id=='pit lane' then return end
  for _,prefix in ipairs({'','turn','t','section','sector','zakret','kurve','corner','bend','curve','sektor'}) do
    if id:match('^'..prefix..' *%d+[a-z]?$') then return end
  end
  return s
end

-- Some tracks ship their descriptions only as data/sections.ini.
-- Use the file for the active layout only. Ranges can wrap at the line.
function Names.sections(text)
  local list={}
  if type(text)~='string' or #text>262144 then return list end
  local row
  for part in text:gsub('^\239\187\191',''):gmatch('[^\r\n]+') do
    local h=part:match('^%s*%[([^%]]+)%]')
    if h then
      if #list>=512 then break end
      row=h:upper():match('^SECTION_%d+$') and {} or nil
      if row then list[#list+1]=row end
    elseif row then
      local k,v=part:match('^%s*(%a+)%s*=%s*([^;]*)')
      if k then
        k=k:upper()
        v=v:match('^%s*(.-)%s*$')
        if k=='TEXT' or k=='NAME' then row.label=Names.clean(v:gsub('^"(.-)"$','%1'))
        elseif k=='IN' or k=='OUT' then row[k]=tonumber(v) end
      end
    end
  end
  return list
end

local function fileName(ranges,p)
  local label
  for _,r in ipairs(ranges) do
    local a,b=r.IN,r.OUT
    if r.label and a and b and a>=0 and a<=1 and b>=0 and b<=1 and a~=b
        and ((a<b and p>=a and p<b) or (a>b and (p>=a or p<b))) then
      if label and label~=r.label then return end
      label=r.label
    end
  end
  return label
end

-- Geometry relative to a distinctive anchor, independent of how many
-- minor bends the detector counts. Distances are approximate. See docs.
local poznan = {
  {0,'right','Duża Patelnia',.024,'Baba Jaga'},
  {.133,'left','Sławińskiego',.030,'Sławiniak','Uśmiech Szatana'},
  {.188,'left','Niepojęty',.023},
  {.334,'right','Mała Patelnia',.034,'Trybuny'},
  {.427,'left','Lewy po Małej Patelni',.017},
  {.457,'right','Wyjście na krótką prostą',.019},
  {.546,'right','Szybki prawy',.028},
  {.608,'left','Szybki lewy',.019},
  {.634,'right','Szykana',.014},
  {.658,'right','Pod Mostek',.025},
  {.813,'right','Prosta w prostą',.027,'Na prostą startową'},
}
local gp = {
  {0,'right','Castrol-S',.018,'Yokohama-S'},
  {.04,'left','Mercedes-Arena',.020},
  {.08,'left','Mercedes-Arena',.019},
  {.109,'right','Mercedes-Arena',.019},
  {.20,'left','Valvoline-Kurve',.021},
  {.235,'right','Ford-Kurve',.022},
  {.353,'right','Dunlop-Kehre',.031},
  {.425,'left','Michael-Schumacher-S',.019},
  {.456,'right','Michael-Schumacher-S',.019},
  {.539,'left','Kumho-Kurve',.022},
  {.577,'right','Bit-Kurve',.024},
  {.665,'right','ADVAN-Bogen',.030,'Hatzenbachbogen'},
  {.750,'left','Veedol-Schikane',.023,'NGK-Schikane'},
  {.770,'right','Veedol-Schikane',.020,'NGK-Schikane'},
  {.820,'right','Coca-Cola-Kurve',.023},
}
-- Approximate Nordschleife section windows in thousandths of a lap.
-- Adapted from the JJ Ying Nürburgring Map, MIT notice below.
local north = {
  {6,14,'Sabine-Schmitz-Kurve'}, {19,32,'Hatzenbachbogen'}, {33,63,'Hatzenbach'},
  {65,76,'Hocheichen'}, {80,116,'Quiddelbacher Höhe'}, {117,127,'Flugplatz'},
  {129,139,'Kottenborn'}, {163,172,'Schwedenkreuz'}, {179,188,'Aremberg'},
  {205,237,'Fuchsröhre'}, {237,256,'Adenauer Forst'}, {277,296,'Metzgesfeld'},
  {305,313,'Kallenhard'}, {319,328,'Spiegelkurve'}, {329,343,'Dreifach-Rechts'},
  {347,359,'Wehrseifen'}, {372,383,'Breidscheid'}, {385,392,'Ex-Mühle'},
  {408,417,'Lauda-Links'}, {420,432,'Bergwerk'}, {466,480,'Kesselchen'},
  {513,526,'Mutkurve'}, {531,544,'Klostertal'}, {552,560,'Steilstrecke'},
  {571,586,'Caracciola-Karussell',nil,'Karussell'}, {624,633,'Hohe Acht'}, {636,650,'Hedwigshöhe'},
  {650,660,'Wippermann'}, {662,681,'Eschbach'}, {681,701,'Brünnchen'},
  {705,715,'Eiskurve'}, {721,745,'Pflanzgarten I'}, {746,762,'Pflanzgarten II'},
  {763,783,'Stefan-Bellof-S'}, {793,810,'Schwalbenschwanz'}, {815,824,'Kleines Karussell'},
  {834,850,'Galgenkopf'}, {853,945,'Döttinger Höhe'}, {947,959,'Antoniusbuche'},
  {966,979,'Tiergarten'}, {981,994,'Hohenrain-Schikane'},
}

local function position(track,c) return (c.apexCell-1)/track.n end
local function anchor(track,low,high)
  local best
  for _,c in ipairs(track.corners) do
    local p=position(track,c)
    if p>=low and p<=high and c.dir=='right' and c.angleDeg and c.angleDeg>=85
        and (not best or c.angleDeg>best.angleDeg) then best=c end
  end
  return best and position(track,best)
end

local function fallback(track,id)
  local length=track.lengthM or 0
  local key=fold(id):gsub(' ','')
  local byTurn={}
  if key:find('reverse') or key:find('drift') or key:find('kart') or key:find('backwards') then return byTurn end
  local range,zero
  if key:find('poznan') and length>=3900 and length<=4250 then
    range,zero=poznan,anchor(track,.035,.185)
  elseif key:find('nurburgring') and length>=4950 and length<=5300 then
    range,zero=gp,anchor(track,.06,.17)
  elseif (key:find('nordschleife') or key:find('nurburgring')) and length>=20000 and length<=21400
      and not key:find('tourist') and not key:find('endurance') and not key:find('sprint') and not key:find('btg') then
    for _,c in ipairs(track.corners) do
      local p=position(track,c)*1000
      for _,r in ipairs(north) do
        if p>=r[1] and p<r[2] then byTurn[c]=r break end
      end
    end
  end
  if range and zero then
    local distance={}
    for _,row in ipairs(range) do
      local nearest,delta=nil,row[4]
      for _,c in ipairs(track.corners) do
        local d=math.abs(position(track,c)-zero-row[1])
        if c.dir==row[2] and d<delta then nearest,delta=c,d end
      end
      if nearest and (not distance[nearest] or delta<distance[nearest]) then
        byTurn[nearest],distance[nearest]=row,delta
      end
    end
  end
  -- Dęby is the last pronounced left on the full lap. Weak changes of
  -- direction at the chicane may be missing in a particular racing line.
  if range==poznan and zero then
    for i=#track.corners,1,-1 do
      local c=track.corners[i]
      if c.dir=='left' and (c.angleDeg or 0)>=25 then
        local d=position(track,c)-zero
        if d>.57 and d<.65 then
          byTurn[c]={d,'left','Dęby',0,byTurn[c] and byTurn[c][3] or 'Ostatni lewy'}
        end
        break
      end
    end
  end
  return byTurn
end

function Names.apply(track,id,lookup,sectionText)
  local native,defaults=Names.sections(sectionText),fallback(track,id or '')
  local names,count={},0
  for i,c in ipairs(track.corners) do
    local p=position(track,c)
    local label,origin
    if lookup then
      local ok,value=pcall(lookup,p)
      if ok then label=Names.clean(value) end
    end
    if label then origin='game'
    else
      label=fileName(native,p)
      if label then origin='layout' end
    end
    local row=defaults[c]
    if not label and row then label,origin=row[3],'guide' end
    c.tag='T'..i
    c.nickname,c.nameSource=label,origin
    c.name=label and (c.tag..' · '..label) or c.tag
    c.aliases=nil
    if label then
      count=count+1
      names[c.apexCell]={dir=c.dir,label=label}
      local aliases={}
      if row and row[5] then
        for _,n in ipairs({row[3],row[5],row[6]}) do
          if n~=label then aliases[#aliases+1]=n end
        end
      end
      if #aliases>0 then c.aliases=aliases end
    end
  end
  track.names,track.namedCount=names,count
  return names
end

-- Accept Polish and German names with or without diacritics. Repeated
-- section names need an explicit turn number to disambiguate.
function Names.find(track,question)
  local q=' '..fold(question)..' '
  local found,longest={},0
  for i,c in ipairs(track and track.corners or {}) do
    local function consider(name)
      local n=fold(name)
      if #n>=3 and #n>=longest and q:find(' '..n..' ',1,true) then
        if #n>longest then found={} longest=#n end
        if found[#found]~=i then found[#found+1]=i end
      end
    end
    if c.nickname then consider(c.nickname) end
    for _,a in ipairs(c.aliases or {}) do consider(a) end
  end
  if #found==1 then return found[1] end
  if #found>1 then return nil,found end
end
-- Short search terms are matched literally in the parked directory.
function Names.includes(c,term)
  local query=fold(term)
  if query=='' then return true end
  if query:match('^t%d+$') then return fold(c.tag or c.name)==query end
  if fold(c.name):find(query,1,true) then return true end
  for _,a in ipairs(c.aliases or {}) do if fold(a):find(query,1,true) then return true end end
  return false
end
return Names
--[[
MIT License

Copyright (c) 2025 JJ Ying

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
]]
