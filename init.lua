-- volumover_remote v4: contrôle à distance (fichiers JSON) + Corner1/Corner2 + Show + SAUVEGARDE PERSISTANTE
-- Auteur: toi + ChatGPT — Licence: MIT

local modname = minetest.get_current_modname() or "volumover_remote"
local S = (minetest.get_translator and minetest.get_translator(modname)) or function(s) return s end

minetest.register_privilege("volmove", {
    description = S("Déplacer/rotater un volume de nodes"),
    give_to_singleplayer = true
})

local storage = minetest.get_mod_storage()
local corners = {}  -- [playername] = {pos1=vector, pos2=vector}

-- ==== Persistence helpers ====
local function idx_key(player) return "idx:"..player end
local function sel_key(player, name) return "sel:"..player..":"..name end
local function last_key(player) return "last:"..player end

local function read_index(player)
    local s = storage:get_string(idx_key(player))
    if s == "" then return {} end
    local ok, t = pcall(minetest.parse_json, s)
    return (ok and type(t)=="table") and t or {}
end

local function write_index(player, t)
    storage:set_string(idx_key(player), minetest.write_json(t) or "[]")
end

local function save_selection(player, name, minp, maxp)
    if not (player and name and minp and maxp) then return false, "Données manquantes" end
    local idx = read_index(player)
    local found = false
    for i,n in ipairs(idx) do if n == name then found = true break end end
    if not found then table.insert(idx, name) end
    write_index(player, idx)
    storage:set_string(sel_key(player, name), minetest.write_json({minp=minp, maxp=maxp}) or "")
    -- Met à jour "last" aussi
    storage:set_string(last_key(player), minetest.write_json({minp=minp, maxp=maxp}) or "")
    return true
end

local function delete_selection(player, name)
    local idx = read_index(player)
    local nidx = {}
    for _,n in ipairs(idx) do if n ~= name then table.insert(nidx, n) end end
    write_index(player, nidx)
    storage:set_string(sel_key(player, name), "")
    return true
end

local function load_selection(player, name)
    local s = storage:get_string(sel_key(player, name))
    if s == "" then return nil end
    local ok, t = pcall(minetest.parse_json, s)
    if not ok or type(t) ~= "table" or not t.minp or not t.maxp then return nil end
    return t.minp, t.maxp
end

local function load_last(player)
    local s = storage:get_string(last_key(player))
    if s == "" then return nil end
    local ok, t = pcall(minetest.parse_json, s)
    if not ok or type(t) ~= "table" or not t.minp or not t.maxp then return nil end
    return t.minp, t.maxp
end

-- ==== Utils ====
local function sort_corners(p1, p2)
    return {
        x = math.min(p1.x, p2.x),
        y = math.min(p1.y, p2.y),
        z = math.min(p1.z, p2.z),
    }, {
        x = math.max(p1.x, p2.x),
        y = math.max(p1.y, p2.y),
        z = math.max(p1.z, p2.z),
    }
end

local function pos_in_box(p, minp, maxp)
    return p.x >= minp.x and p.x <= maxp.x
       and p.y >= minp.y and p.y <= maxp.y
       and p.z >= minp.z and p.z <= maxp.z
end

local function show_box(minp, maxp, playername)
    local step = 1
    for x = minp.x, maxp.x, step do
        for y = minp.y, maxp.y, math.max(1, (maxp.y-minp.y)) do
            for z = minp.z, maxp.z, step do
                if (x==minp.x or x==maxp.x) or (z==minp.z or z==maxp.z) or (y==minp.y or y==maxp.y) then
                    minetest.add_particle({
                        pos = {x=x+0.5, y=y+0.5, z=z+0.5},
                        velocity = {x=0,y=0,z=0},
                        expirationtime = 1.2,
                        size = 2,
                        texture = "default_mese_crystal.png",
                        playername = playername,
                        glow = 5,
                    })
                end
            end
        end
    end
end

-- facedir rotation tables
local facedir_rot_y_plus90 = { [0]=1,2,3,0, 5,6,7,4, 9,10,11,8, 13,14,15,12, 17,18,19,16, 21,22,23,20 }
local facedir_rot_y_minus90 = {}; for k,v in pairs(facedir_rot_y_plus90) do facedir_rot_y_minus90[v]=k end

local function rotate_param2_y(param2, dir)
    if type(param2) ~= "number" then return param2 end
    if dir == "left" then return facedir_rot_y_plus90[param2] or param2
    else return facedir_rot_y_minus90[param2] or param2 end
end

local function rot_rel_y_90(v, dir)
    if dir == "left" then return {x=-v.z,y=v.y,z=v.x}
    else return {x=v.z,y=v.y,z=-v.x} end
end

local AIR_CID = minetest.get_content_id("air")
local function union_boxes(a_min, a_max, b_min, b_max)
    return {x=math.min(a_min.x,b_min.x),y=math.min(a_min.y,b_min.y),z=math.min(a_min.z,b_min.z)},
           {x=math.max(a_max.x,b_max.x),y=math.max(a_max.y,b_max.y),z=math.max(a_max.z,b_max.z)}
end
local function nint(x) if x>=0 then return math.floor(x+0.5) else return math.ceil(x-0.5) end end

-- ==== VoxelManip transform ====
local function transform_and_place(minp, maxp, op, arg, actor_name)
    local size = { x = maxp.x - minp.x, y = maxp.y - minp.y, z = maxp.z - minp.z }
    local sx, sy, sz = size.x + 1, size.y + 1, size.z + 1

    local dest_minp, dest_maxp, rot_dir, delta
    local pivot = arg.pivot or "center"

    if op == "move" then
        delta = {x=arg.x or arg.dx or 0, y=arg.y or arg.dy or 0, z=arg.z or arg.dz or 0}
        dest_minp = vector.add(minp, delta)
        dest_maxp = vector.add(maxp, delta)

    elseif op == "rot" then
        rot_dir = arg.dir
        if pivot == "min" then
            local dsize = { x = size.z, y = size.y, z = size.x }
            local minrel = {x=0,y=0,z=0}
            local first = true
            for rz=0, size.z do for ry=0, size.y do for rx=0, size.x do
                local r = rot_rel_y_90({x=rx,y=ry,z=rz}, rot_dir)
                if first then minrel={x=r.x,y=r.y,z=r.z}; first=false
                else if r.x<minrel.x then minrel.x=r.x end if r.y<minrel.y then minrel.y=r.y end if r.z<minrel.z then minrel.z=r.z end end
            end end end
            dest_minp = {x=minp.x+minrel.x, y=minp.y+minrel.y, z=minp.z+minrel.z}
            dest_maxp = {x=dest_minp.x+dsize.x, y=dest_minp.y+dsize.y, z=dest_minp.z+dsize.z}
        else
            local Cx = (minp.x + maxp.x + 1) / 2
            local Cz = (minp.z + maxp.z + 1) / 2
            local dsx, dsz = sz, sx
            dest_minp = { x = nint(Cx - dsx/2), y = minp.y, z = nint(Cz - dsz/2) }
            dest_maxp = { x = dest_minp.x + dsx - 1, y = minp.y + sy - 1, z = dest_minp.z + dsz - 1 }
        end
    else
        return false, "Opération inconnue"
    end

    local umin, umax = union_boxes(minp, maxp, dest_minp, dest_maxp)
    local vm = minetest.get_voxel_manip()
    local emin, emax = vm:read_from_map(umin, umax)
    local area = VoxelArea:new{MinEdge=emin, MaxEdge=emax}
    local data = vm:get_data()
    local p2_data = vm:get_param2_data()

    local facedir_cid = {}
    local function cid_is_facedir(cid)
        local v = facedir_cid[cid]
        if v ~= nil then return v end
        local name = minetest.get_name_from_content_id(cid)
        local def = name and minetest.registered_nodes[name]
        v = def and (def.paramtype2=="facedir" or def.paramtype2=="colorfacedir") or false
        facedir_cid[cid] = v
        return v
    end

    local metas = {}
    for z=minp.z,maxp.z do for y=minp.y,maxp.y do for x=minp.x,maxp.x do
        local vi = area:index(x, y, z)
        local m = minetest.get_meta({x=x,y=y,z=z})
        if m then
            local mt = m:to_table()
            if (next(mt.fields or {}) ~= nil) or (mt.inventory and next(mt.inventory) ~= nil) then
                metas[vi] = mt
            end
        end
    end end end

    local carry_players = {}
    for _,player in ipairs(minetest.get_connected_players()) do
        local p = player:get_pos()
        local pin = {x=math.floor(p.x+0.5), y=math.floor(p.y+0.5), z=math.floor(p.z+0.5)}
        if pos_in_box(pin, minp, maxp) then table.insert(carry_players, {ref=player, pos=p}) end
    end

    local snapshot_cid, snapshot_p2 = {}, {}
    local function cindex(rx,ry,rz) return ((rz*(size.y+1))+ry)*(size.x+1)+rx+1 end

    for z=minp.z,maxp.z do for y=minp.y,maxp.y do for x=minp.x,maxp.x do
        local vi = area:index(x, y, z)
        local rx, ry, rz = x-minp.x, y-minp.y, z-minp.z
        local i = cindex(rx, ry, rz)
        snapshot_cid[i] = data[vi]
        snapshot_p2[i]  = p2_data[vi] or 0
        data[vi] = AIR_CID
        p2_data[vi] = 0
        minetest.get_meta({x=x,y=y,z=z}):from_table(nil)
    end end end

    if op == "move" then
        for rz=0,sz-1 do for ry=0,sy-1 do for rx=0,sx-1 do
            local i = cindex(rx, ry, rz)
            local vi = area:index(dest_minp.x+rx, dest_minp.y+ry, dest_minp.z+rz)
            data[vi] = snapshot_cid[i]
            p2_data[vi] = snapshot_p2[i] or 0
        end end end
    else
        if pivot == "min" then
            local dmin = dest_minp
            local minrel = {x=0,y=0,z=0}; local first=true
            for rz=0,sz-1 do for ry=0,sy-1 do for rx=0,sx-1 do
                local r=rot_rel_y_90({x=rx,y=ry,z=rz}, rot_dir)
                if first then minrel={x=r.x,y=r.y,z=r.z}; first=false
                else if r.x<minrel.x then minrel.x=r.x end if r.y<minrel.y then minrel.y=r.y end if r.z<minrel.z then minrel.z=r.z end end
            end end end
            for rz=0,sz-1 do for ry=0,sy-1 do for rx=0,sx-1 do
                local i = cindex(rx,ry,rz)
                local cid = snapshot_cid[i]; local p2 = snapshot_p2[i] or 0
                local r = rot_rel_y_90({x=rx,y=ry,z=rz}, rot_dir)
                local dx = dmin.x + (r.x - minrel.x)
                local dy = dmin.y + (r.y - minrel.y)
                local dz = dmin.z + (r.z - minrel.z)
                local vi = area:index(dx,dy,dz)
                if cid_is_facedir(cid) then p2 = rotate_param2_y(p2, rot_dir) end
                data[vi] = cid; p2_data[vi] = p2
            end end end
        else
            local Cx = (minp.x + maxp.x + 1) / 2
            local Cz = (minp.z + maxp.z + 1) / 2
            for rz=0,sz-1 do for ry=0,sy-1 do for rx=0,sx-1 do
                local i = cindex(rx,ry,rz)
                local cid = snapshot_cid[i]; local p2 = snapshot_p2[i] or 0
                local xc = minp.x + rx + 0.5
                local zc = minp.z + rz + 0.5
                local ox,oz = xc - Cx, zc - Cz
                local nx,nz
                if rot_dir=="left" then nx,nz = -oz, ox else nx,nz = oz, -ox end
                local dx = math.floor(Cx + nx)
                local dz = math.floor(Cz + nz)
                local dy = dest_minp.y + ry
                local vi = area:index(dx,dy,dz)
                if cid_is_facedir(cid) then p2 = rotate_param2_y(p2, rot_dir) end
                data[vi] = cid; p2_data[vi] = p2
            end end end
        end
    end

    -- metas (copie si existait)
    if op == "move" then
        for z=minp.z,maxp.z do for y=minp.y,maxp.y do for x=minp.x,maxp.x do
            local vi = area:index(x,y,z)
            local mt = metas[vi]
            if mt then
                local rx,ry,rz = x-minp.x, y-minp.y, z-minp.z
                local dx,dy,dz = dest_minp.x+rx, dest_minp.y+ry, dest_minp.z+rz
                minetest.get_meta({x=dx,y=dy,z=dz}):from_table(mt)
            end
        end end end
    else
        local Cx = (minp.x + maxp.x + 1) / 2
        local Cz = (minp.z + maxp.z + 1) / 2
        for z=minp.z,maxp.z do for y=minp.y,maxp.y do for x=minp.x,maxp.x do
            local vi = area:index(x,y,z); local mt = metas[vi]
            if mt then
                local xc,zc = x+0.5, z+0.5
                local ox,oz = xc - Cx, zc - Cz
                local nx,nz
                if rot_dir=="left" then nx,nz = -oz, ox else nx,nz = oz, -ox end
                local dx = math.floor(Cx + nx)
                local dz = math.floor(Cz + nz)
                local dy = dest_minp.y + (y - minp.y)
                minetest.get_meta({x=dx,y=dy,z=dz}):from_table(mt)
            end
        end end end
    end

    vm:set_data(data); vm:set_param2_data(p2_data); vm:write_to_map(true)
    minetest.fix_light(umin, umax)

    for _,cp in ipairs(carry_players) do
        local p = cp.pos
        local nx, nz
        if op == "move" then
            nx, nz = p.x + delta.x, p.z + delta.z
        else
            local Cx = (minp.x + maxp.x + 1) / 2
            local Cz = (minp.z + maxp.z + 1) / 2
            local rx, rz = p.x - Cx, p.z - Cz
            if rot_dir=="left" then nx, nz = Cx - rz, Cz + rx else nx, nz = Cx + rz, Cz - rx end
        end
        cp.ref:set_pos({x=nx, y=p.y, z=nz})
    end

    -- Persiste la dernière sélection actuelle (dest)
    storage:set_string(last_key(actor_name), minetest.write_json({minp=dest_minp, maxp=dest_maxp}) or "")

    minetest.chat_send_player(actor_name, S("Volume déplacé."))
    return true, dest_minp, dest_maxp
end

-- ==== Restaurer auto la dernière sélection à la connexion ====
minetest.register_on_joinplayer(function(player)
    local name = player:get_player_name()
    local minp, maxp = load_last(name)
    if minp and maxp then
        corners[name] = {pos1=minp, pos2=maxp}
        minetest.chat_send_player(name, S("[volumover] Dernière sélection restaurée."))
    end
end)

-- ==== Chatcommands: set corners ====
minetest.register_chatcommand("corner_volume_1", {
    params = "",
    description = S("Définir le coin 1 du volume (position actuelle)"),
    privs = {interact=true},
    func = function(name)
        local player = minetest.get_player_by_name(name)
        if not player then return false, "Player not found." end
        local p = vector.round(player:get_pos())
        corners[name] = corners[name] or {}; corners[name].pos1 = p
        show_box(p, p, name)
        return true, string.format(S("Coin 1 défini en %d,%d,%d"), p.x, p.y, p.z)
    end
})
minetest.register_chatcommand("corner_volume_2", {
    params = "",
    description = S("Définir le coin 2 du volume (position actuelle)"),
    privs = {interact=true},
    func = function(name)
        local player = minetest.get_player_by_name(name)
        if not player then return false, "Player not found." end
        local p = vector.round(player:get_pos())
        corners[name] = corners[name] or {}; corners[name].pos2 = p
        local c = corners[name]
        if c.pos1 and c.pos2 then
            local minp,maxp = sort_corners(c.pos1, c.pos2); show_box(minp, maxp, name)
            -- Sauvegarde auto comme "last"
            storage:set_string(last_key(name), minetest.write_json({minp=minp, maxp=maxp}) or "")
            return true, S("Coin 2 défini. Volume prêt.")
        else
            return true, S("Coin 2 défini. Définis aussi le coin 1.")
        end
    end
})

-- ==== Passerelle fichiers ====
local worldpath = minetest.get_worldpath()
local inbox  = worldpath .. "/volumover_inbox"
local outbox = worldpath .. "/volumover_outbox"
minetest.mkdir(inbox); minetest.mkdir(outbox)

local function read_file(path) local f=io.open(path,"rb"); if not f then return nil end local s=f:read("*a"); f:close(); return s end
local function safe_write_json(path, tbl) local s=minetest.write_json(tbl); minetest.safe_file_write(path, s or "{}") end

local function process_cmd(cmd)
    local actor = cmd.actor or ""
    local op = cmd.op; local args = cmd.args or {}

    -- Corner1/Corner2
    if op == "corner1" or op == "corner2" then
        local player = minetest.get_player_by_name(actor or "")
        if not player then return false, "Joueur introuvable: "..(actor or "?") end
        local p = vector.round(player:get_pos())
        corners[actor] = corners[actor] or {}
        if op == "corner1" then
            corners[actor].pos1 = p
            show_box(p, p, actor)
            return true, {corner=1, pos=p}
        else
            corners[actor].pos2 = p
            local c = corners[actor]
            if c.pos1 and c.pos2 then
                local minp,maxp = sort_corners(c.pos1, c.pos2); show_box(minp, maxp, actor)
                storage:set_string(last_key(actor), minetest.write_json({minp=minp, maxp=maxp}) or "")
            end
            return true, {corner=2, pos=p}
        end
    end

    -- Show selection
    if op == "show" then
        local minp,maxp
        if cmd.selection and cmd.selection.minp and cmd.selection.maxp then
            minp = cmd.selection.minp; maxp = cmd.selection.maxp
        else
            local c = corners[actor or ""]
            if not (c and c.pos1 and c.pos2) then
                local lmin, lmax = load_last(actor or "")
                if lmin and lmax then c = {pos1=lmin, pos2=lmax}; corners[actor] = c end
            end
            if not (c and c.pos1 and c.pos2) then
                return false, "Volume incomplet pour l'acteur "..(actor or "?")
            end
            minp,maxp = sort_corners(c.pos1, c.pos2)
        end
        show_box(minp, maxp, actor)
        return true, {shown=true}
    end

    -- Save / Load / List / Delete
    if op == "save" then
        local name = (args.name or "")..""
        if name == "" then return false, "Nom de sauvegarde manquant" end
        local c = corners[actor or ""]
        if not (c and c.pos1 and c.pos2) then
            local lmin, lmax = load_last(actor or "")
            if lmin and lmax then c = {pos1=lmin, pos2=lmax}; corners[actor] = c end
        end
        if not (c and c.pos1 and c.pos2) then
            return false, "Aucune sélection à sauvegarder"
        end
        local minp,maxp = sort_corners(c.pos1, c.pos2)
        local ok, err = save_selection(actor, name, minp, maxp)
        if ok then return true, {saved=name, minp=minp, maxp=maxp} else return false, err end
    elseif op == "load" then
        local name = (args.name or "")..""
        if name == "" then return false, "Nom de sauvegarde manquant" end
        local minp, maxp = load_selection(actor, name)
        if not minp then return false, "Sauvegarde introuvable: "..name end
        corners[actor] = {pos1=minp, pos2=maxp}
        storage:set_string(last_key(actor), minetest.write_json({minp=minp, maxp=maxp}) or "")
        show_box(minp, maxp, actor)
        return true, {loaded=name, minp=minp, maxp=maxp}
    elseif op == "list" then
        local idx = read_index(actor)
        return true, {names=idx}
    elseif op == "delete" then
        local name = (args.name or "")..""
        if name == "" then return false, "Nom de sauvegarde manquant" end
        delete_selection(actor, name)
        return true, {deleted=name}
    elseif op == "load_last" then
        local minp, maxp = load_last(actor)
        if not minp then return false, "Aucune dernière sélection" end
        corners[actor] = {pos1=minp, pos2=maxp}
        show_box(minp, maxp, actor)
        return true, {loaded="last", minp=minp, maxp=maxp}
    end

    -- Operations move/rot (comme avant)
    local minp,maxp
    if cmd.selection and cmd.selection.minp and cmd.selection.maxp then
        minp = cmd.selection.minp; maxp = cmd.selection.maxp
    else
        local c = corners[actor or ""]
        if not (c and c.pos1 and c.pos2) then
            local lmin, lmax = load_last(actor or "")
            if lmin and lmax then c = {pos1=lmin, pos2=lmax}; corners[actor] = c end
        end
        if not (c and c.pos1 and c.pos2) then
            return false, "Volume incomplet pour l'acteur "..(actor or "?")
        end
        minp,maxp = sort_corners(c.pos1, c.pos2)
    end

    if op == "move" then
        local ok,a,b = transform_and_place(minp,maxp,"move", {x=args.x or args.dx or 0, y=args.y or args.dy or 0, z=args.z or args.dz or 0}, actor)
        if ok and not cmd.selection then
            corners[actor].pos1={x=a.x,y=a.y,z=a.z}; corners[actor].pos2={x=b.x,y=b.y,z=b.z}
            storage:set_string(last_key(actor), minetest.write_json({minp=a, maxp=b}) or "")
        end
        return ok, ok and {minp=a, maxp=b} or a
    elseif op == "rot" then
        local dir = args.dir=="left" and "left" or "right"
        local pivot = args.pivot=="min" and "min" or "center"
        local ok,a,b = transform_and_place(minp,maxp,"rot", {dir=dir,pivot=pivot}, actor)
        if ok and not cmd.selection then
            corners[actor].pos1={x=a.x,y=a.y,z=a.z}; corners[actor].pos2={x=b.x,y=b.y,z=b.z}
            storage:set_string(last_key(actor), minetest.write_json({minp=a, maxp=b}) or "")
        end
        return ok, ok and {minp=a, maxp=b} or a
    else
        return false, "Opération inconnue"
    end
end

local scan_accum=0
minetest.register_globalstep(function(dtime)
    scan_accum = scan_accum + dtime
    if scan_accum < 0.2 then return end
    scan_accum = 0

    local list = minetest.get_dir_list(inbox, false) or {}
    local processed=0
    for _,fname in ipairs(list) do
        if processed>=6 then break end
        if fname:sub(-5)==".json" then
            local fpath=inbox.."/"..fname
            local s = read_file(fpath)
            os.remove(fpath)
            if s and #s>0 then
                local ok, cmd = pcall(minetest.parse_json, s)
                local ack = { id=fname:gsub("%.json$",""), ok=false }
                if ok and type(cmd)=="table" then
                    local ok2, res = process_cmd(cmd)
                    if ok2 then ack.ok=true; ack.result=res else ack.ok=false; ack.error=res end
                else
                    ack.ok=false; ack.error="JSON invalide"
                end
                safe_write_json(outbox.."/"..ack.id..".json", ack)
            end
            processed = processed + 1
        end
    end
end)
