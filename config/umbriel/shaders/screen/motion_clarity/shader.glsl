// ============================================================================
// Optimized Multiscale Motion Clarity & LCD Smear Hider for Umbriel WM
// ============================================================================
// Toggle on/off with F10 (effect-screen-toggle in config.toml).
// ============================================================================

const float FINE_DEBLUR    = 0.58;
const float WIDE_DEBLUR    = 0.36;
const float LOCAL_CLARITY  = 0.16;
const float DARK_SMEAR_FIX = 0.015;

const vec3 LUMA_W = vec3(0.2126, 0.7152, 0.0722);

vec4 screen(vec2 uv) {
    vec2 px  = 1.0 / max(umbriel_size, vec2(1.0));
    vec2 px2 = px * 2.0;

    vec4 base = umbriel_sample(uv);
    vec3 c    = base.rgb;

    // 1px cross taps
    vec3 n1 = umbriel_sample(uv + vec2(0.0, -px.y)).rgb;
    vec3 s1 = umbriel_sample(uv + vec2(0.0,  px.y)).rgb;
    vec3 w1 = umbriel_sample(uv + vec2(-px.x, 0.0)).rgb;
    vec3 e1 = umbriel_sample(uv + vec2( px.x, 0.0)).rgb;

    // 2px diagonal taps
    vec3 nw2 = umbriel_sample(uv + vec2(-px2.x, -px2.y)).rgb;
    vec3 ne2 = umbriel_sample(uv + vec2( px2.x, -px2.y)).rgb;
    vec3 sw2 = umbriel_sample(uv + vec2(-px2.x,  px2.y)).rgb;
    vec3 se2 = umbriel_sample(uv + vec2( px2.x,  px2.y)).rgb;

    vec3 min_nbr = min(c, min(min(n1, s1), min(w1, e1)));
    vec3 max_nbr = max(c, max(max(n1, s1), max(w1, e1)));

    vec3 avg1 = 0.25 * (n1 + s1 + w1 + e1);
    vec3 avg2 = 0.25 * (nw2 + ne2 + sw2 + se2);

    float diff1 = abs(dot(c - avg1, LUMA_W));
    float edge_weight = clamp(diff1 * 14.0, 0.0, 1.0) * (1.0 - clamp(diff1 * 2.5, 0.0, 1.0) * 0.3);

    vec3 detail = (c - avg1) * (FINE_DEBLUR * (0.65 + 0.75 * edge_weight))
                + (c - avg2) * (WIDE_DEBLUR * (0.50 + 0.50 * edge_weight));

    vec3 margin = (max_nbr - min_nbr) * 0.12;
    vec3 res = clamp(c + detail, min_nbr - margin, max_nbr + margin);

    // Local clarity without extra mix()
    vec3 local_mean = 0.5 * (avg1 + avg2);
    res = clamp(res + (res - local_mean) * (0.45 * LOCAL_CLARITY), 0.0, 1.0);

    // Fast dark-smear lift without exp()
    float luma = dot(res, LUMA_W);
    float dark_mask = max(1.0 - luma * 4.0, 0.0);
    res += (DARK_SMEAR_FIX * dark_mask * dark_mask) * (1.0 - res);

    return vec4(clamp(res, 0.0, 1.0), base.a);
}
