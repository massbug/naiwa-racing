// Deciduous pockets follow the stream crossings and last switchback.
// World-space masks agree across sector boundaries and foliage LODs.
vec2 woodland_colour(vec3 root) {
 float first=1.-smoothstep(32.,87.,abs(root.x-126.));
 float second=1.-smoothstep(51.,133.,abs(root.x-665.));
 float falls=1.-smoothstep(55.,134.,abs(root.x-1264.));
 float high=1.-smoothstep(16.,54.,abs(root.y+603.));
 float corridor=smoothstep(-744.,-612.,root.z);
 return clamp(vec2(.85*first+.43*second+.74*high,falls)*corridor,vec2(0.),vec2(1.));
}

