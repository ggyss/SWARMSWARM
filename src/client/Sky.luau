--!nonstrict
-- A camera-sized paper sky. All layers are local and have a fixed instance budget.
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

local function tint(f,a,b)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(C(a),C(b))
	g.Parent = f
	return g
end

local palettes = {
	{"439ae5","fff2cf","84bfce","559bb7"},
	{"966acc","ffd293","cb83af","9a6baa"},
	{"232656","9887ca","6562a1","44417c"},
	{"0c1034","654a9c","493775","2c2157"},
}

function Sky.new(panel,origin,biomes,unit)
	local self = setmetatable({panel=panel,origin=origin,biomes=biomes,unit=unit,layers={},hills={}},Sky)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(3200,1000)
	gui.LightInfluence = 0
	gui.Parent = panel
	local sky = shape(gui,1600,500,3200,1000,"ffffff")
	self.gradient = tint(sky,"439ae5","fff2cf")
	for i=3,1,-1 do
		local d = 122 + i*40
		shape(sky,2015,265,d,d,"fff7b5",.9,999)
	end
	self.sun = shape(sky,2015,265,132,132,"fff4bf",0,999)
	self.stars = shape(sky,0,0,0,0,"ffffff",1)
	local rng = Random.new(121)
	for i=1,75 do
		local x,y,s = rng:NextInteger(600,2600),rng:NextInteger(70,820),rng:NextInteger(2,6)
		shape(self.stars,x,y,s,s,"fff4db",.24,nil,45)
		if i%6==0 then
			shape(self.stars,x,y,2,19,"fffafa",.35)
			shape(self.stars,x,y,14,2,"fffafa",.35)
		end
	end
	for j=1,2 do
		for i=-6,6 do
			local h = rng:NextInteger(320,660) - math.max(0,2-math.abs(i))*120
			local hill = shape(sky,1600+i*210+j*55,1220-h/2+j*60,330,h+400,"ffffff",.25,165,12)
			table.insert(self.hills,{hill,j+2})
		end
	end
	for i=1,12 do
		local x = 1600 + (i%2==0 and -1 or 1)*rng:NextInteger(385,905)
		local y = i*100
		local group = shape(sky,x,y,0,0,"ffffff",1)
		local s = rng:NextNumber(.5,1.25)
		if i%5==0 then
			-- Striped survey balloons, tether lines and wicker gondolas.
			for _,sign in {-1,1} do
				shape(group,sign*13,44,3,48,"79518e",0,nil,sign*15)
			end
			shape(group,0,68,30,22,"995672",0,6)
			shape(group,0,0,90,100,"ef6980",0,45)
			shape(group,0,0,54,100,"ffdfaa",0,27)
			shape(group,0,0,20,100,"f5827b",0,10)
			shape(group,-25,-27,11,20,"ffffff",.35,6,32)
		else
			shape(group,0,0,240*s,38*s,"dbeaff",.32,30)
			for k=-1,1 do
				local d = (k==0 and 105 or 65)*s
				shape(group,k*58*s,-d*.37,d,d,"fffaff",.32,100)
			end
		end
		table.insert(self.layers,{group,x,y,s})
	end
	return self
end

function Sky:update(t,y)
	self.panel.Position = self.origin + Vector3.new(0,y,40)
	local m = y/self.unit
	local index,blend = 1,0
	for i=2,#self.biomes do
		local edge = self.biomes[i].from
		if m>=edge then
			index,blend=i,0
		elseif m>edge-15 then
			blend=(m-edge+15)/15
		end
	end
	local key = index*100+math.floor(blend*40)
	if key~=self.key then
		self.key=key
		local function color(n)
			return C(palettes[index][n]):Lerp(C(palettes[math.min(4,index+1)][n]),blend)
		end
		self.gradient.Color=ColorSequence.new(color(1),color(2))
		self.stars.Visible=index>=3
		self.sun.BackgroundColor3=index>=3 and C("e5eaff") or C("fff4bf")
		for _,pair in self.hills do pair[1].BackgroundColor3=color(pair[2]) end
	end
	for _,layer in self.layers do
		local x = layer[2]+30*math.sin(t*.16+layer[3])
		local v = (layer[3]+y*layer[4]*1.65+t*2)%1200-100
		layer[1].Position=UDim2.fromOffset(x,v)
	end
end

return Sky
