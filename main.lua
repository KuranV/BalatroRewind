--- Balatro Rewind
-- Snapshots the run every time the game saves itself (each hand drawn, shop,
-- blind select, round end, pack open...) and lets you jump back 10-60 seconds
-- of play from the in-game Options menu. Disabled in multiplayer lobbies.

REWIND = REWIND or {}
local R = REWIND

R.CHOICES = {10, 20, 30, 40, 50, 60} -- seconds
R.KEEP = 60                           -- keep history covering this many seconds
R.MAX_SNAPSHOTS = 200                 -- hard cap on memory use

R.clock = 0          -- seconds of unpaused in-run play time
R.history = {}       -- { {t = clock, data = packed string}, ... } oldest first
R.restoring = false

-- Multiplayer / Co-op both expose MP.LOBBY.code while in a lobby.
function R.is_singleplayer()
  if MP and MP.LOBBY and MP.LOBBY.code then return false end
  return true
end

function R.clear()
  R.history = {}
  R.clock = 0
end

local function prune()
  local h = R.history
  -- Drop snapshots older than KEEP seconds, but always keep the newest one
  -- older than KEEP so a full 60s rewind still has a target.
  local cutoff = R.clock - R.KEEP
  while #h >= 2 and h[2].t <= cutoff do table.remove(h, 1) end
  while #h > R.MAX_SNAPSHOTS do table.remove(h, 1) end
end

function R.capture()
  if R.restoring or not R.is_singleplayer() then return end
  if not (G.culled_table and G.STAGE == G.STAGES.RUN) then return end
  local ok, packed = pcall(STR_PACK, G.culled_table)
  if not ok or not packed then return end
  local last = R.history[#R.history]
  if last and last.data == packed then
    return
  end
  R.history[#R.history + 1] = {t = R.clock, data = packed}
  prune()
end

-- Snapshot whose time is the latest one <= clock - secs (or the oldest one).
function R.find_target(secs)
  local h = R.history
  if #h == 0 then return nil end
  local want = R.clock - secs
  local target_i = 1
  for i = #h, 1, -1 do
    if h[i].t <= want then target_i = i; break end
  end
  -- Never "rewind" to the current state; that would do nothing.
  if target_i == #h and #h > 1 and h[#h].t > want then target_i = #h - 1 end
  return target_i
end

function R.can_rewind()
  return G.STAGE == G.STAGES.RUN and R.is_singleplayer() and #R.history >= 1
end

function R.rewind(secs)
  if not R.can_rewind() then return end
  local i = R.find_target(secs)
  if not i then return end
  local snap = R.history[i]
  local ok, save = pcall(STR_UNPACK, snap.data)
  if not ok or type(save) ~= 'table' then return end
  -- Drop everything after the target; the target itself stays so we can
  -- rewind further back from here.
  for j = #R.history, i + 1, -1 do R.history[j] = nil end
  R.clock = snap.t
  R.restoring = true
  G.FUNCS.exit_overlay_menu()
  G.FUNCS.start_run(nil, {savetext = save})
end

---------------------------------------------------------------- hooks

local save_run_ref = save_run
function save_run(...)
  local ret = save_run_ref(...)
  R.capture()
  return ret
end

local game_update_ref = Game.update
function Game:update(dt, ...)
  if G.STAGE == G.STAGES.RUN and not G.SETTINGS.paused then
    R.clock = R.clock + dt
  end
  return game_update_ref(self, dt, ...)
end

-- New run / continue from menu starts a fresh history; a rewind does not.
local start_run_ref = G.FUNCS.start_run
G.FUNCS.start_run = function(e, args, ...)
  if not R.restoring then R.clear() end
  return start_run_ref(e, args, ...)
end

-- The rewind finishes once the saved run has actually been rebuilt.
local game_start_run_ref = Game.start_run
function Game:start_run(...)
  local ret = game_start_run_ref(self, ...)
  R.restoring = false
  return ret
end

local go_to_menu_ref = G.FUNCS.go_to_menu
G.FUNCS.go_to_menu = function(...)
  R.clear()
  return go_to_menu_ref(...)
end

---------------------------------------------------------------- UI

local function rewind_button()
  local enabled = R.can_rewind()
  return UIBox_button{
    id = 'rewind_button',
    label = {'Rewind'},
    button = 'rewind_menu',
    colour = enabled and G.C.GREEN or G.C.UI.BACKGROUND_INACTIVE,
    minw = 5,
  }
end

-- Put the Rewind button right under "New Run" in the Options menu.
local function inject(node)
  if type(node) ~= 'table' or type(node.nodes) ~= 'table' then return false end
  for k, child in pairs(node.nodes) do
    local inner = type(child) == 'table' and child.nodes and child.nodes[1]
    if inner and inner.config and inner.config.id == 'restart_button' then
      node.nodes[k] = {n = G.UIT.R, config = {align = 'cm', padding = 0}, nodes = {
        child,
        {n = G.UIT.R, config = {minh = 0.2}, nodes = {}},
        rewind_button(),
      }}
      return true
    end
    if inject(child) then return true end
  end
  return false
end

local options_ref = create_UIBox_options
function create_UIBox_options(...)
  local t = options_ref(...)
  if G.STAGE == G.STAGES.RUN and R.is_singleplayer() then
    pcall(inject, t)
  end
  return t
end

local function fmt_ago(secs)
  local i = R.find_target(secs)
  if not i then return 'no snapshot' end
  local ago = math.floor(R.clock - R.history[i].t + 0.5)
  return ago .. 's ago'
end

function R.create_menu()
  local rows = {
    {n = G.UIT.R, config = {align = 'cm', padding = 0.1}, nodes = {
      {n = G.UIT.T, config = {text = 'Rewind how far?', scale = 0.55, colour = G.C.UI.TEXT_LIGHT, shadow = true}},
    }},
  }
  local line = {}
  for idx, s in ipairs(R.CHOICES) do
    line[#line + 1] = UIBox_button{
      id = 'rewind_' .. s,
      label = {s .. 's', fmt_ago(s)},
      scale = 0.45,
      button = 'rewind_pick',
      colour = G.C.GREEN,
      minw = 1.8, minh = 1.1,
      col = true,
    }
    if idx % 3 == 0 then
      rows[#rows + 1] = {n = G.UIT.R, config = {align = 'cm', padding = 0.1}, nodes = line}
      line = {}
    end
  end
  if #line > 0 then rows[#rows + 1] = {n = G.UIT.R, config = {align = 'cm', padding = 0.1}, nodes = line} end
  rows[#rows + 1] = {n = G.UIT.R, config = {align = 'cm', padding = 0.05}, nodes = {
    {n = G.UIT.T, config = {text = 'Jumps to the closest save point at or before that time.', scale = 0.3, colour = G.C.UI.TEXT_INACTIVE}},
  }}
  return create_UIBox_generic_options({back_func = 'options', contents = rows})
end

G.FUNCS.rewind_menu = function(e)
  if not R.can_rewind() then return end
  G.SETTINGS.paused = true
  G.FUNCS.overlay_menu{definition = R.create_menu()}
end

G.FUNCS.rewind_pick = function(e)
  local id = e and e.config and e.config.id or ''
  local secs = tonumber(id:match('^rewind_(%d+)$'))
  if secs then R.rewind(secs) end
end
