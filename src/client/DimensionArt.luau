--!nonstrict
-- Secret skies on Sky's fixed canvas. Leave a quiet channel for the climb.
local DimensionArt = {}
DimensionArt.__index = DimensionArt
local color = Color3.fromHex
local offset = UDim2.fromOffset

local function paper(parent,x,y,w,h,tint,opacity,round,angle)
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(.5,.5)
	f.Position = offset(x,y)
	f.Size = offset(w,h)
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color(tint)
	f.BackgroundTransparency = 1-opacity
	f.Rotation = angle or 0
	if round then
		local radius = Instance.new("UICorner")
		radius.CornerRadius = UDim.new(0,round)
		radius.Parent = f
	end
	f.Parent = parent
	return f
end

local function group(parent,x,y)
	return paper(parent,x,y,0,0,"ffffff",0)
end

local function wash(frame,a,b,angle)
	local g = Instance.new("UIGradient")
	g.Rotation = angle
	g.Color = ColorSequence.new(color(a),color(b))
	g.Parent = frame
end

local function shard(parent,x,y,w,h,tilt,tip,base)
	local stone = group(parent,x,y)
	stone.Rotation = tilt
	local d = w*math.sqrt(.5)
	paper(stone,0,0,d,d,tip,.92,nil,45)
	wash(paper(stone,0,h/2,w,h,"ffffff",1),tip,base,90)
	paper(stone,w*.24,h/2,w*.52,h,"241c67",.36)
	paper(stone,-w*.36,h*.39,w*.08,h*.78,"ffffff",.52,4)
	paper(stone,0,0,d*.5,d*.5,"ffffff",.28,nil,45)
end

local function cavern(parent,side)
	local shelves = {}
	local violet = side == 1
	local tip = violet and "eeafff" or "66ffe6"
	local base = violet and "733aba" or "225bbb"
	for _,dir in {-1,1} do
		local shelf = group(parent,0,dir*510)
		shelves[dir] = shelf
		if dir == -1 then shelf.Rotation = 180 end
		local sign = side*dir
		local h = (sign == 1 and 295 or 160)
		shard(shelf,sign*100,-h*.69,112,h,-sign*18,"8972ee","33236a")
		shard(shelf,-sign*53,-h,82,h+90,-sign*12,tip,base)
		shard(shelf,-sign*130,-h*.44,54,h*.72,-sign*31,"91dafa","553497")
		shard(shelf,sign*65,-88,74,160,sign*22,tip,base)
	end
	return shelves
end

local function jelly(parent,tint)
	-- Soft halo, long filaments, scalloped bell and little pearl markings.
	paper(parent,0,-8,220,220,tint,.07,120)
	paper(parent,0,-8,161,161,tint,.12,90)
	for i=-2,2 do
		local h = 72+(2-math.abs(i))*22
		local strand = group(parent,i*20,8)
		strand.Rotation = i*5
		paper(strand,0,h/2,5,h,tint,.65,5)
		paper(strand,0,h,8,8,"ddffff",.85,5)
	end
	local clip = group(parent,0,-27)
	clip.Size = offset(136,78)
	clip.ClipsDescendants = true
	wash(paper(clip,68,68,136,136,"ffffff",.88,68),"edffff",tint,90)
	for i=-2,2 do
		paper(parent,i*26,10,28,22,tint,.94,11)
	end
	paper(parent,-25,-42,29,10,"ffffff",.74,6,-32)
	for i=1,3 do
		paper(parent,12+i*11,-15-i*4,6,6,"ffffff",.85,4)
	end
end

local function build(sky,lagoon)
	local frame = paper(sky,1600,500,3200,1000,"ffffff",1)
	frame.Name = lagoon and "Moonpool" or "PrismGrotto"
	frame.ZIndex = 5
	frame.Visible = false
	local scene = {frame=frame,parts={},actors={},level=-1}
	if lagoon then
		wash(frame,"188895","131841",90)
		for i=-4,4 do
			paper(frame,1600+i*186,205,24+(i%3)*49,920,"98fff4",.075,nil,21)
		end
	else
		wash(frame,"21154d","5655a7",90)
	end
	for _,side in {-1,1} do
		for i=1,3 do
			local actor = group(frame,0,0)
			local scale = Instance.new("UIScale")
			scale.Parent = actor
			local x = ({445,665,835})[i]*side
			local y = 500
			local shelves
			if lagoon then
				y = ({365,689,220})[i]+side*89
				jelly(actor,side*i == 1 and "ff92dc" or "5cffe9")
			else
				shelves = cavern(actor,side)
			end
			table.insert(scene.actors,{frame=actor,scale=scale,x=x,y=y,size=1-(i-1)*.22,shelves=shelves})
		end
	end
	local rng = Random.new(795)
	for _=1,54 do
		local x = rng:NextNumber(-1120,1120)
		local y = rng:NextNumber(22,978)
		local d = rng:NextNumber(3,11)
		local alpha = math.abs(x)<290 and .19 or .53
		if lagoon then
			paper(frame,1600+x,y,d,d,"adfffa",alpha*.42,12)
			paper(frame,1600+x-d*.2,y-d*.2,d*.34,d*.34,"ffffff",alpha,5)
		else
			paper(frame,1600+x,y,d,d,"ffedfe",alpha,nil,45)
			if d>8 then paper(frame,1600+x,y,2,d*2.7,"ffffff",alpha,2) end
		end
	end
	for _,part in frame:GetDescendants() do
		if part:IsA("Frame") and part.BackgroundTransparency<1 then
			scene.parts[part] = 1-part.BackgroundTransparency
		end
	end
	return scene
end

function DimensionArt.new(skyFrame)
	return setmetatable({sky=skyFrame,cache={}},DimensionArt)
end

function DimensionArt:update(kind,weight,t,reduced,spread)
	local scene = self.cache[kind]
	if self.active and (self.active~=scene or weight<=0) then
		self.active.frame.Visible = false
		self.active = nil
	end
	if weight<=0 or (kind~="Crystal" and kind~="Lagoon") then return end
	local lagoon = kind=="Lagoon"
	if not scene then
		scene = build(self.sky,lagoon)
		self.cache[kind] = scene
	end
	self.active = scene
	local level = math.floor(math.clamp(weight,0,1)*60+.5)/60
	if level~=scene.level then
		scene.level = level
		scene.frame.BackgroundTransparency = 1-level
		for part,opacity in scene.parts do
			part.BackgroundTransparency = 1-level*opacity
		end
	end
	spread = math.clamp(spread or 1,.35,1)
	if scene.spread~=spread or (lagoon and (not reduced or not scene.still)) then
		scene.spread,scene.still = spread,reduced
		for i,a in scene.actors do
			local bob = lagoon and not reduced and math.sin(t*.86+i*3.8) or 0
			if lagoon then
				a.scale.Scale = a.size*spread
			else
				-- Keep both roots offscreen as the clusters shrink on phones.
				a.scale.Scale = spread
				for dir,shelf in a.shelves do
					shelf.Position = offset(0,dir*510/spread)
				end
			end
			a.frame.Position = offset(1600+(a.x+10*bob)*spread,a.y+25*bob)
		end
	end
	scene.frame.Visible = true
end

return DimensionArt
