// xy = projected driver center, z = intrusion into the camera boom.
// Every layer samples the same screen cells, including the eyes and glass.
// Uncorrelated holes in the wheels, rider and hull would fill one another in.
instance uniform vec3 sight_cut = vec3(0.0);

bool cut_rival(vec2 pixel, vec2 uv, vec2 viewport) {
    if (sight_cut.z <= 0.0 || IN_SHADOW_PASS) return false;

    vec2 offset = (uv - sight_cut.xy) * vec2(viewport.x / viewport.y, 0.88);
    float outside = smoothstep(0.13, 0.43, length(offset));
    float cut = sight_cut.z * mix(0.93, 0.62, outside);

    // Choose between two screen-locked grids. Stretching one grid with
    // distance to the driver would make the dots crawl as the camera moves.
    float pitch = max(2.0, floor(viewport.y / 420.0 + 0.5));
    vec2 cell = floor(pixel / pitch);
    if (outside < 1.0) {
        float select_grid = fract(dot(cell, vec2(0.75487767, 0.56984029)));
        if (select_grid >= outside) cell = floor(pixel / (pitch - 1.0));
    }
    float threshold = fract(52.982 * fract(dot(cell, vec2(0.06711056, 0.00583715))));
    return threshold < cut;
}
