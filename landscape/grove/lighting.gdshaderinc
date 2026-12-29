// Two-sided sprays and perturbed rock normals can face away from both
// the camera and the sun. Mobile's fallback GGX pipeline can flash blue
// there while a specialization compiles. Keep the authored normal for
// diffuse light and fade to a matte finish across the grazing angle.
// Only include and call this on Mobile. An identity function on Forward+
// also changes the generated shader and invalidates the shipped libraries.
float grove_roughness(float authored, vec3 n, vec3 eye) {
    return mix(1.,authored,smoothstep(.01,.06,dot(n,eye)));
}
