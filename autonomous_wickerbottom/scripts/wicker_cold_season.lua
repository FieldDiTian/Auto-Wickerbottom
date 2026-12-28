-- Early spring is as cold as winter: the air starts at 5 degrees and passes 15
-- a fifth of the way in. Clothes, fires and raids asked for winter itself. On
-- the first day of spring she met a Deerclops bareheaded with the winter hat in
-- her pack, lost a degree a second, and it followed her home (SV1).
return function()
    local s=TheWorld.state
    return s.iswinter or s.isspring and (s.seasonprogress or 1)<.25 or (s.temperature or 35)<15
end
