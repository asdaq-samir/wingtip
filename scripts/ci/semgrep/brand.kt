// Semgrep's own test of brand.yml (`semgrep --test scripts/ci/semgrep`).
// ruleid: brand-android
val a = Color(0xFF112233)
// ruleid: brand-android
Text("x", fontSize = 13.sp)
// ruleid: brand-android
Modifier.padding(horizontal = 8.dp, vertical = foo(2))
// ruleid: brand-android
Row(horizontalArrangement = Arrangement.spacedBy(12.dp))
// ruleid: brand-android
val s = RoundedCornerShape(10.dp)
// ok: brand-android
val t = RoundedCornerShape(2.dp).then(Modifier.padding(0.dp)).size(24.dp)
// ok: brand-android
val u = 0.sp // 12.sp in a comment
