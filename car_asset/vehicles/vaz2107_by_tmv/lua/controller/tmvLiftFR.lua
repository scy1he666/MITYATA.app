local M={type="auxiliary"}
local links={}
local t,goal,settle=0,0,0
local function reset()
  t,goal,settle=0,0,0
end
local function init()
  reset()
  links={}
  for cid,beam in pairs(v.data.beams) do
    if beam.tmvLift=="FR" then
      local a,b=v.data.nodes[beam.id1],v.data.nodes[beam.id2]
      if string.sub(a.name or "",1,1)~="d" then a,b=b,a end
      local p,q=a.pos,b.pos
      local len=math.sqrt((p.x-q.x)^2+(p.y-q.y)^2+(p.z-q.z)^2)
      links[#links+1]={beam.cid or cid,p.x*(-1)-.75,p.y+.64,p.z-.86,q.y+.64,q.z-.86,1/len,q.x*(-1)-.75}
    end
  end
  if #links~=16 then log("E","tmvLiftFR","Missing lift links: "..#links) end
end
local function toggle()
  if #links~=16 then return end
  goal=1-goal
  settle=0
  if goal==1 then controller.getControllerSafe("doorFRCoupler").detachGroup() end
end
local function ease(x)
  x=math.min(1,math.max(0,x))
  return x*x*(3-2*x)
end
local function update(dt)
  if t==goal then return end
  t=math.min(1,math.max(0,t+(goal*2-1)*dt/2.2))
  local swing=ease(t/.34)
  local lift=ease((t-.25)/.75)
  local angle=math.rad(54)*lift
  local wing=math.rad(4)*lift
  local cw,sw=math.cos(wing),math.sin(wing)
  local c,s=math.cos(angle),math.sin(angle)
  local yaw=.32*swing+.46*lift
  local u,w=math.cos(yaw),math.sin(yaw)
  local roll=.18*lift
  local cr,sr=math.cos(roll),math.sin(roll)
  for _,b in ipairs(links) do
    local across=cr*b[2]-sr*b[4]
    local up=sr*b[2]+cr*b[4]
    local lateral=u*across+w*b[3]
    local rear=u*b[3]-w*across
    local y=c*rear-s*up-b[5]
    local height=s*rear+c*b[4]
    local x=cw*lateral+sw*height+.042*swing-b[8]
    local z=cw*height-sw*lateral-b[6]
    if not obj:beamIsBroken(b[1]) then
      obj:setBeamLengthRefRatio(b[1],math.sqrt(x*x+y*y+z*z)*b[7])
    end
  end
  if t==0 then settle=.09 end
end
local function updateGFX(dt)
  if settle>0 then
    settle=settle-dt
    if settle<=0 and goal==0 then controller.getControllerSafe("doorFRCoupler").tryAttachGroupImpulse() end
  end
end
M.init=init
M.reset=reset
M.toggle=toggle
M.update=update
M.updateGFX=updateGFX
return M
