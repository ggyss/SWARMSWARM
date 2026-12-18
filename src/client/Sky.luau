--!nonstrict
-- Paper-cut skyline. All coordinates use a 3200 x 1000 canvas. The middle
-- stays quiet for gameplay. No textures or runtime scenery spawning.
local Sky = {}
Sky.__index = Sky
local C = Color3.fromHex
local function shape(parent,x,y,w,h,color,alpha,radius,angle)
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(.5,.5)
	f.Position = UDim2.fromOffset(x,y)
	f.Size = UDim2.fromOffset(w,h)
	f.BackgroundColor3 = C(color)
	f.BackgroundTransparency = alpha or 0
	f.BorderSizePixel = 0
	f.Rotation = angle or 0
	if radius then
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0,radius)
		round.Parent = f
	end
	f.Parent = parent
	return f
end

local function group(parent,x,y)
	return shape(parent,x,y,0,0,"ffffff",1)
end

local function disc(parent,x,y,d,color,alpha)
	return shape(parent,x,y,d,d,color,alpha,999)
end

-- Zenith, haze, horizon, far ridge, near ridge, celestial body, clouds.
local palettes = {
	{"388EDD","97E4F2","FFF0C3","78C6BC","4099A2","FFF4BF","FFFBF4"},
	{"7C6BD0","F9ABBF","FFDB9D","D58BB6","A76BB0","FFE3A5","FFF2EC"},
	{"272551","58538A","BAA7DB","65639E","454379","DDDEFF","A09CCB"},
	{"080E31","20265D","83529F","4C387B","2B2058","A2F5F8","796BB2"},
}

local function mill(g)
	shape(g,0,52,43,113,"FFE7B5",0,10)
	shape(g,0,-6,38,38,"DD7074",0,6,45)
	shape(g,0,51,13,21,"A56772",0,7)
	local rotor = group(g,0,0)
	for i=0,3 do
		local a = math.rad(90*i)
		shape(rotor,40*math.sin(a),-40*math.cos(a),15,72,"FFFDF1",0,6,90*i)
	end
	disc(rotor,0,0,22,"AF596B")
	disc(rotor,0,0,10,"FFD282")
	return rotor
end

local function balloon(g)
	for _,side in {-1,1} do
		shape(g,side*14,52,4,49,"844A74",0,nil,side*16)
	end
	shape(g,0,80,35,24,"844A74",0,7)
	shape(g,0,71,39,6,"FFC989",0,3)
	disc(g,0,0,112,"D64E79")
	shape(g,0,0,71,112,"FFDE9C",0,36)
	shape(g,0,0,26,112,"FF8C78",0,13)
	shape(g,-32,-24,11,22,"FFFFFF",.38,6,34)
end

local function thunder(g)
	-- A bolt under a distant bank, never a flashing danger cue.
	shape(g,-4,42,15,57,"D6C7FF",.2,3,31)
	shape(g,0,64,43,13,"D6C7FF",.2,4,-8)
	shape(g,3,84,13,62,"D6C7FF",.2,3,34)
	shape(g,0,17,210,48,"46457D",0,24)
	for i=-1,1 do disc(g,i*51,-3,i==0 and 111 or 76,"46457D") end
	for i=-1,1 do disc(g,i*51,3,i==0 and 103 or 70,"59518F") end
	for i=1,6 do
		local x = (i<=3 and -1 or 1)*(36+(i%3)*21)
		shape(g,x,60+(i%3)*13,3,20,"BFCCFF",.42,2,19)
	end
end

local function planet(g)
	disc(g,0,0,148,"AB96FA",.85)
	disc(g,0,0,110,"A396EB")
	disc(g,-6,-6,96,"796BD5")
	disc(g,-26,-13,19,"9184E2")
	disc(g,6,-24,9,"9184E2")
	shape(g,0,5,192,10,"F7BCE4",.08,5,-22)
	shape(g,3,14,161,3,"A1EBFF",.15,2,-22)
	disc(g,69,39,21,"9DFAEC")
end

local function cacheOpacity(frame)
	local members = {}
	for _,part in frame:GetDescendants() do
		if part:IsA("Frame") and part.BackgroundTransparency < 1 then
			table.insert(members,{part,1-part.BackgroundTransparency})
		end
	end
	return members
end

local function fade(members,weight)
	for _,entry in members do
		entry[1].BackgroundTransparency = 1-entry[2]*weight
	end
end

function Sky.new(panel,origin,biomes,unit)
	local self = setmetatable({panel=panel,origin=origin,biomes=biomes,unit=unit,
		clouds={},landmarks={},regions={},ridges={},spinners={}},Sky)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(3200,1000)
	gui.LightInfluence = 0
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = panel
	local sky = shape(gui,1600,500,3200,1000,"ffffff")
	self.gradient = Instance.new("UIGradient")
	self.gradient.Rotation = 90
	self.gradient.Parent = sky
	self.sun = group(sky,2000,235)
	for i=3,1,-1 do disc(self.sun,0,0,118+i*47,"FFF7D8",.93) end
	self.sunDisc = disc(self.sun,0,0,132,"FFF4BF")
	local rng = Random.new(121)
	local stars = group(sky,0,0)
	for i=1,66 do
		local x,y = rng:NextInteger(600,2600),rng:NextInteger(70,820)
		local s = rng:NextInteger(2,6)
		shape(stars,x,y,s,s,"FFF4DB",.24,nil,45)
		if i%6==0 then
			shape(stars,x,y,2,19,"FFFAFA",.35)
			shape(stars,x,y,14,2,"FFFAFA",.35)
		end
	end
	self.stars = cacheOpacity(stars)
	for j=1,2 do
		local ridge = group(sky,0,0)
		local pieces = {}
		for i=-6,6 do
			local top = rng:NextInteger(602,735)+j*67+math.max(0,2-math.abs(i))*45
			local f = shape(ridge,1600+i*215+j*50,top+315,342,630,"FFFFFF",.18,171,10)
			table.insert(pieces,f)
		end
		table.insert(self.ridges,{group=ridge,pieces=pieces})
	end
	for index,draw in {mill,balloon,thunder,planet} do
		local region = group(sky,0,0)
		for _,side in {-1,1} do
			local mark = group(region,0,0)
			local rotor = draw(mark)
			if rotor then table.insert(self.spinners,rotor) end
			local scale = Instance.new("UIScale")
			scale.Scale = side==1 and .68 or 1
			scale.Parent = mark
			table.insert(self.landmarks,{frame=mark,index=index,side=side,scale=scale})
		end
		self.regions[index]={frame=region,parts=cacheOpacity(region)}
	end
	for i=1,12 do
		local sign = i%2==0 and -1 or 1
		local cloud = group(sky,0,0)
		local s = rng:NextNumber(.55,1.2)
		local parts = {shape(cloud,0,0,225*s,37*s,"FFFFFF",.45,25)}
		for k=-1,1 do
			local d = (k==0 and 96 or 63)*s
			table.insert(parts,disc(cloud,k*54*s,-d*.34,d,"FFFFFF",.45))
		end
		table.insert(self.clouds,{frame=cloud,parts=parts,x=sign*rng:NextInteger(395,880),phase=i*100,speed=s})
	end
	self.dimension = require(script.Parent.DimensionArt).new(sky)
	self:update(0,0)
	return self
end

function Sky:update(t,y,reduced,realm)
	local now = os.clock()
	local step = math.min(1, (now - (self.lastFrame or now)) / 0.55)
	self.lastFrame = now
	if realm and (self.weight or 0) == 0 then self.realm = realm end
	local entering = realm and realm == self.realm
	self.weight = math.clamp((self.weight or 0) + (entering and step or -step), 0, 1)
	if reduced then t = 0 end
	self.panel.Position = self.origin + Vector3.new(0,y,40)
	local camera = workspace.CurrentCamera
	local size = camera.ViewportSize
	local aspect = size.X/math.max(1,size.Y)
	-- Overscan the viewport when portrait framing widens the field of view.
	local slope = math.tan(math.rad(camera.FieldOfView/2))
	local h = math.max(120,228*slope)
	local w = math.max(384,h*aspect)
	-- The 3200-wide panel is cropped by the camera. Portrait FOV also expands
	-- to show the whole tower, so aspect alone can't place the side art.
	local visibleHalf = 1600 * 224 * slope * aspect / w -- camera to panel is 72 + 40 studs
	local spread = math.clamp(visibleHalf/600,.35,1)
	self.dimension:update(self.realm, self.weight, t, reduced, spread)
	if self.height ~= h or self.width ~= w then
		self.height,self.width = h,w
		self.panel.Size = Vector3.new(w,h,.2)
	end
	local m = y/self.unit
	local index,blend = 1,0
	for i=2,#self.biomes do
		local edge = self.biomes[i].from
		if m >= edge then
			index,blend = i,0
		elseif m > edge-22 then
			local a = (m-edge+22)/22
			blend = a*a*(3-2*a)
		end
	end
	local key = index*128+math.floor(blend*100)
	if key ~= self.key then
		self.key = key
		local function color(n)
			return C(palettes[index][n]):Lerp(C(palettes[math.min(4,index+1)][n]),blend)
		end
		self.gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0,color(1)),
			ColorSequenceKeypoint.new(.59,color(2)),
			ColorSequenceKeypoint.new(1,color(3)),
		})
		self.sunDisc.BackgroundColor3 = color(6)
		fade(self.stars,math.clamp((index+blend-1.8)/1.8,0,1))
		for i,region in self.regions do
			local weight = i==index and 1-blend or (i==index+1 and blend or 0)
			region.frame.Visible = weight>0
			if weight>0 then fade(region.parts,weight) end
		end
		for j,ridge in self.ridges do
			local tint = color(j+3)
			for _,piece in ridge.pieces do piece.BackgroundColor3=tint end
		end
		local cloudTint = color(7)
		for _,cloud in self.clouds do
			for _,part in cloud.parts do part.BackgroundColor3=cloudTint end
		end
	end
	self.sun.Position = UDim2.fromOffset(1600+410*spread,232+(reduced and 0 or 27*math.sin(y*.001)))
	for j,ridge in self.ridges do
		ridge.group.Position = UDim2.fromOffset(0,reduced and 0 or 23*math.sin(y*.002*j))
	end
	for _,mark in self.landmarks do
		if mark.frame.Parent.Visible then
			local side = mark.side
			local base = mark.index==1 and 651 or (side==1 and 535 or 324)
			local drift = reduced and 0 or math.sin(y*.003+side+t*.18)
			mark.frame.Position = UDim2.fromOffset(1600+side*spread*(462+23*drift),
				base+(mark.index==1 and not reduced and 23*math.sin(y*.002) or 55*drift))
			mark.scale.Scale = spread*(side==1 and .68 or 1)
		end
	end
	if self.regions[1].frame.Visible then
		for _,rotor in self.spinners do rotor.Rotation = (t*16+20)%360 end
	end
	for _,cloud in self.clouds do
		local x = 1600+cloud.x*spread+28*math.sin(t*.16+cloud.phase)
		local v = (cloud.phase+(reduced and 0 or y*cloud.speed*1.36+t*2))%1250-120
		cloud.frame.Position = UDim2.fromOffset(x,v)
	end
end

return Sky
