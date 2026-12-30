
local rand = nil
local view_order = nil

local function randomize(tbl)

    --use the same random seed every time
    if not rand then
        rand = math.random(1, 8297094)
    end

    for i=1,#tbl-1 do
        local rand_index = i + rand % (#tbl - i + 1)

        local tmp = tbl[i]
        tbl[i] = tbl[rand_index]
        tbl[rand_index] = tmp
    end

end

local function init(len)

    if not view_order or len > #view_order then
        view_order = {}
        for i=1,len do
            table.insert(view_order, i)
        end
        randomize(view_order)
    end
end

local function make_progress_table(mag, max)
    local inc = max > 1 and (1 - mag)/(max - 1) or 0
    local first = mag/2
    local tbl = {}
    for i=0,max-1 do
        table.insert(tbl, first + inc*i)
    end
    return tbl
end

-- The table only depends on its arguments, which stay the same from frame to frame.
local progress_table, progress_mag, progress_max

return function(page, percent, mag, callback)
    init(#page)
    local max = #view_order

    if mag < 1/max then mag = 1/max end
    if mag > 1 then mag = 1 end

    local negative = percent < 0

    if negative then
        percent = -percent
    end

    if mag ~= progress_mag or max ~= progress_max then
        progress_table, progress_mag, progress_max = make_progress_table(mag, max), mag, max
    end

    local half_mag = mag/2
    local count = #progress_table
    for i, prog in ipairs(progress_table) do
        local index = negative and count - i + 1 or i
        local icon = page[view_order[index]]
        if not icon then
        elseif percent < prog - half_mag then
            callback(icon, 0)
        elseif percent > prog + half_mag then
            callback(icon, negative and -1 or 1)
        else
            local p = (percent - prog + half_mag)/mag
            if negative then
                p = -p
            end
            callback(icon, p)
        end
    end

end
