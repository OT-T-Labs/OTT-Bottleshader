// MIT License - Copyright (c) 2026 Cyrie. See Shaders/Bottle Liquid PC.shader.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;
using UnityEditor;
using UnityEngine;

namespace OTTLabs.Liquids.Editor
{
    /// <summary>
    /// OTT Labs > Bottle Shader > Profile from Mesh. Sets a bottle of your own up for the
    /// shaders: measures its cavity (liquid) mesh in slices up the object's +Y axis, bakes
    /// the profile texture with the fill plane's volume table (BottleProfileBake), writes
    /// _BoundsY, _ProfileTex and _ProfileOn to both materials, and checks the things a
    /// bottle has to get right: the cavity on the axis and clear of the glass, glass and
    /// liquid in one object space at real size, and a stopper tag in uv2.x or _HasCap off.
    /// </summary>
    public class BottleProfileFromMesh : EditorWindow
    {
        private const int Slices = 2048;
        private const int Bins = 72;
        private const float MinClearance = 0.0001f;   // 0.1 mm, object units read as metres

        /// <summary>A cavity mesh measured in slices up its Y axis, in its object space.</summary>
        public class Cavity
        {
            public float y0, y1, rMax, yStart, dy;
            public float[] area, radius, exponent, aspect, offAxis;
            public float[,] binMax;
            public double volume;
            public int openEdges;
            public float openMinY, openMaxY;
            public bool wideAlongZ;
            public int nonRound;

            public float At(float[] a, float y)
            {
                float t = Mathf.Clamp((y - yStart) / dy, 0f, a.Length - 1);
                int i = Mathf.Min((int)t, a.Length - 2);
                return Mathf.Lerp(a[i], a[i + 1], t - i);
            }
        }

        private struct Acc
        {
            public double area2, cx, cz;
            public float maxAbsX, maxAbsZ, maxR;
        }

        [SerializeField] private MeshFilter _liquid;
        [SerializeField] private MeshFilter _glass;
        [SerializeField] private bool _byVolume = true;
        [SerializeField] private bool _projection = true;
        [SerializeField] private bool _clearMaps = true;
        [SerializeField] private string _path = "";
        [SerializeField] private string _report = "";
        private Vector2 _scroll;

        [MenuItem("OTT Labs/Bottle Shader/Profile from Mesh")]
        public static void Open()
        {
            BottleProfileFromMesh w = GetWindow<BottleProfileFromMesh>(false, "Bottle Profile", true);
            if (w._liquid == null) w.TakeSelection();
        }

        private void TakeSelection()
        {
            GameObject go = Selection.activeGameObject;
            if (go == null) return;
            foreach (MeshRenderer r in go.GetComponentsInChildren<MeshRenderer>(true))
            {
                MeshFilter f = r.GetComponent<MeshFilter>();
                if (f == null) continue;
                foreach (Material m in r.sharedMaterials)
                {
                    if (m == null || m.shader == null) continue;
                    if (m.shader.name.StartsWith("OTT Labs/Bottle Liquid", StringComparison.Ordinal)) _liquid = f;
                    if (m.shader.name.StartsWith("OTT Labs/Bottle Glass", StringComparison.Ordinal)) _glass = f;
                }
            }
            _path = DefaultPath(_liquid);
            _report = "";
        }

        private void OnGUI()
        {
            EditorGUILayout.HelpBox(
                "For a bottle of your own: the liquid renderer's mesh is the cavity, modelled in metres with +Y up " +
                "and its axis on the object's Y axis; the glass shares its transform. Bake writes the profile texture " +
                "and sets both materials up for it. See the README, \"Your own bottle\".", MessageType.None);

            EditorGUI.BeginChangeCheck();
            _liquid = (MeshFilter)EditorGUILayout.ObjectField(
                new GUIContent("Liquid (cavity)", "The renderer with the Bottle Liquid material; its mesh is the cavity"),
                _liquid, typeof(MeshFilter), true);
            _glass = (MeshFilter)EditorGUILayout.ObjectField(
                new GUIContent("Glass", "The renderer with the Bottle Glass material"),
                _glass, typeof(MeshFilter), true);
            if (EditorGUI.EndChangeCheck()) { _path = DefaultPath(_liquid); _report = ""; }
            if (GUILayout.Button("Take from Selection")) TakeSelection();

            EditorGUILayout.Space();
            _byVolume = EditorGUILayout.ToggleLeft(new GUIContent(
                "Fill is a share of the volume",
                "On: _Fill 0.5 is half the drink, and a sip off the fill takes the same amount wherever the level " +
                "stands. Off: _Fill is a share of the cavity's height upright, as on the package's own bottles."), _byVolume);
            _projection = EditorGUILayout.ToggleLeft(new GUIContent(
                "Label projection from the glass mesh",
                "Sets the glass's _ProjectY to the glass mesh's base and top, the height the label, normal and wear " +
                "maps are projected over."), _projection);
            _clearMaps = EditorGUILayout.ToggleLeft(new GUIContent(
                "Clear what was made for the package's bottles",
                "Glass Normal and Wear maps, foil, knurl and cork bands on the glass material: they are laid out " +
                "for the package's bottles and land in the wrong places on another one."), _clearMaps);

            EditorGUILayout.BeginHorizontal();
            _path = EditorGUILayout.TextField("Profile asset", _path);
            if (GUILayout.Button("...", GUILayout.Width(28)))
            {
                string dir = string.IsNullOrEmpty(_path) ? "Assets" : Path.GetDirectoryName(_path);
                string name = string.IsNullOrEmpty(_path) ? "Bottle Profile" : Path.GetFileNameWithoutExtension(_path);
                string p = EditorUtility.SaveFilePanelInProject("Profile texture", name, "asset", "", dir);
                if (!string.IsNullOrEmpty(p)) _path = p;
            }
            EditorGUILayout.EndHorizontal();

            EditorGUILayout.BeginHorizontal();
            using (new EditorGUI.DisabledScope(_liquid == null))
            {
                if (GUILayout.Button("Check")) _report = Check(_liquid, _glass);
                if (GUILayout.Button("Bake and Apply"))
                    _report = BakeAndApply(_liquid, _glass, _path, _byVolume, _projection, _clearMaps);
            }
            EditorGUILayout.EndHorizontal();

            if (!string.IsNullOrEmpty(_report))
            {
                _scroll = EditorGUILayout.BeginScrollView(_scroll);
                EditorGUILayout.TextArea(_report, EditorStyles.wordWrappedLabel);
                EditorGUILayout.EndScrollView();
            }
        }

        // ------------------------------------------------------------------ API

        /// <summary>Measures and reports, changes nothing.</summary>
        public static string Check(MeshFilter liquid, MeshFilter glass)
        {
            StringBuilder sb = new StringBuilder();
            Inspect(liquid, glass, sb);
            return sb.ToString();
        }

        /// <summary>Bakes the profile texture to path and sets both materials up for it.</summary>
        public static string BakeAndApply(MeshFilter liquid, MeshFilter glass, string path, bool byVolume,
            bool projection, bool clearMaps)
        {
            StringBuilder sb = new StringBuilder();
            Cavity cav = Inspect(liquid, glass, sb);
            if (cav == null) return sb.ToString();

            string root = PackageRoot();
            if (string.IsNullOrEmpty(path) || !path.StartsWith("Assets/", StringComparison.Ordinal)
                || !path.EndsWith(".asset", StringComparison.Ordinal))
                return sb.AppendLine("NOT BAKED: the profile asset needs a path under Assets/ ending in .asset.").ToString();
            if (root != null && path.StartsWith(root, StringComparison.Ordinal))
                return sb.AppendLine("NOT BAKED: the profile asset would land inside the package, which an update replaces.").ToString();

            List<Material> liquidMats = Materials(liquid, "OTT Labs/Bottle Liquid");
            List<Material> glassMats = glass != null ? Materials(glass, "OTT Labs/Bottle Glass") : new List<Material>();
            foreach (Material m in Concat(liquidMats, glassMats))
            {
                string mp = AssetDatabase.GetAssetPath(m);
                if (root != null && mp.StartsWith(root, StringComparison.Ordinal))
                    return sb.AppendLine("NOT BAKED: " + mp + " is one of the package's own materials. Duplicate it, " +
                                         "assign the copy and bake again.").ToString();
            }
            if (liquidMats.Count == 0)
                sb.AppendLine("The liquid renderer has no Bottle Liquid material; only the texture is written.");

            string check;
            Color[] px = BottleProfileBake.Bake(r => cav.At(cav.radius, r), y => cav.At(cav.exponent, y),
                y => cav.At(cav.aspect, y), y => cav.At(cav.area, y), cav.y0, cav.y1, cav.rMax, byVolume, out check);
            string dir = Path.GetDirectoryName(path).Replace('\\', '/');
            if (!AssetDatabase.IsValidFolder(dir))
            {
                Directory.CreateDirectory(dir);
                AssetDatabase.Refresh();
            }
            Texture2D tex = BottleProfileBake.Write(path, px, Path.GetFileNameWithoutExtension(path));
            AssetDatabase.SaveAssets();
            sb.AppendLine(F("Baked {0} ({1} x {2}, fill by {3}). Tilt: {4}.", path, BottleProfileBake.Width,
                px.Length / BottleProfileBake.Width, byVolume ? "volume" : "height", check));

            Vector4 bounds = new Vector4(cav.y0, cav.y1, cav.rMax, 0f);
            Undo.RecordObjects(Concat(liquidMats, glassMats).ToArray(), "Bottle Profile from Mesh");
            foreach (Material m in Concat(liquidMats, glassMats))
            {
                m.SetVector("_BoundsY", bounds);
                m.SetTexture("_ProfileTex", tex);
                m.SetFloat("_ProfileOn", 1f);
                EditorUtility.SetDirty(m);
            }
            if (liquidMats.Count > 0)
                sb.AppendLine(F("Liquid: _BoundsY ({0:F4}, {1:F4}, {2:F4}), _ProfileTex, _ProfileOn 1.", cav.y0, cav.y1, cav.rMax));

            if (glassMats.Count > 0)
            {
                Mesh gm = glass.sharedMesh;
                bool stopper = StopperTag(gm) == 1;
                Bounds gb = gm.bounds;
                foreach (Material m in glassMats)
                {
                    m.SetFloat("_HasCap", stopper ? 1f : 0f);
                    if (projection) m.SetVector("_ProjectY", new Vector4(gb.min.y, gb.max.y, 0f, 0f));
                    if (clearMaps)
                    {
                        m.SetTexture("_BumpMap", null);
                        m.SetTexture("_WearTex", null);
                        m.SetVector("_FoilBand", Vector4.zero);
                        m.SetVector("_HeelBand", Vector4.zero);
                        m.SetVector("_CorkBand", Vector4.zero);
                    }
                    EditorUtility.SetDirty(m);
                }
                sb.Append(F("Glass: the same three, _HasCap {0}", stopper ? 1 : 0));
                if (projection) sb.Append(F(", _ProjectY ({0:F4}, {1:F4})", gb.min.y, gb.max.y));
                if (clearMaps) sb.Append(", Glass Normal and Wear cleared, foil, knurl and cork bands 0,0");
                sb.AppendLine(".");
            }
            AssetDatabase.SaveAssets();
            if (byVolume)
                sb.AppendLine("_Fill now counts volume on both materials: a value carried over from a package " +
                              "bottle stands lower in a narrow neck than it did.");
            return sb.ToString();
        }

        /// <summary>For scripts and MCP: the same by scene paths ("Root/Child").</summary>
        public static string BakeAndApplyAt(string liquidPath, string glassPath, string assetPath, bool byVolume,
            bool projection, bool clearMaps)
        {
            MeshFilter l = Find(liquidPath), g = string.IsNullOrEmpty(glassPath) ? null : Find(glassPath);
            if (l == null) return "No MeshFilter at " + liquidPath;
            return BakeAndApply(l, g, assetPath, byVolume, projection, clearMaps);
        }

        /// <summary>For scripts and MCP: Check by scene paths.</summary>
        public static string CheckAt(string liquidPath, string glassPath)
        {
            MeshFilter l = Find(liquidPath), g = string.IsNullOrEmpty(glassPath) ? null : Find(glassPath);
            if (l == null) return "No MeshFilter at " + liquidPath;
            return Check(l, g);
        }

        /// <summary>The pixels a cavity mesh bakes to, and its _BoundsY: for comparisons.</summary>
        public static Color[] BakePixels(Mesh cavity, bool byVolume, out Vector4 boundsY, out string error)
        {
            boundsY = Vector4.zero;
            Cavity cav = Measure(cavity, out error);
            if (cav == null) return null;
            boundsY = new Vector4(cav.y0, cav.y1, cav.rMax, 0f);
            string check;
            return BottleProfileBake.Bake(r => cav.At(cav.radius, r), y => cav.At(cav.exponent, y),
                y => cav.At(cav.aspect, y), y => cav.At(cav.area, y), cav.y0, cav.y1, cav.rMax, byVolume, out check);
        }

        // ------------------------------------------------------------ inspection

        private static Cavity Inspect(MeshFilter liquid, MeshFilter glass, StringBuilder sb)
        {
            if (liquid == null || liquid.sharedMesh == null)
            {
                sb.AppendLine("No liquid mesh.");
                return null;
            }
            string error;
            Cavity cav = Measure(liquid.sharedMesh, out error);
            if (cav == null)
            {
                sb.AppendLine("NOT USABLE: " + error);
                return null;
            }

            Vector3 s = liquid.transform.lossyScale;
            float H = cav.y1 - cav.y0;
            double ml = cav.volume * Math.Abs((double)s.x * s.y * s.z) * 1e6;
            sb.AppendLine(F("Cavity: y {0:F4} to {1:F4}, widest {2:F4} (object units); {3:F0} ml at this scale, " +
                            "{4:F1} cm tall in the world.", cav.y0, cav.y1, cav.rMax, ml, H * s.y * 100f));
            string section = cav.nonRound > 0
                ? F("Section: not round on {0} of {1} slices, fitted as a superellipse (square or flat).", cav.nonRound, Slices)
                : "Section: round.";

            List<string> warn = new List<string>();
            if (Mathf.Abs(s.x - s.y) > 1e-3f * Mathf.Abs(s.y) || Mathf.Abs(s.z - s.y) > 1e-3f * Mathf.Abs(s.y))
                warn.Add(F("The scale is not uniform ({0:F3}, {1:F3}, {2:F3}): the shaders need a uniform one.", s.x, s.y, s.z));
            else if (Mathf.Abs(s.y - 1f) > 0.01f)
                warn.Add(F("The bottle is scaled {0:F3} in the world. The shaders take object units as metres for the " +
                           "bottle's size and the world for the head, foam and bubbles, so a scaled bottle carries " +
                           "unscaled foam and bubbles. Model it at the size it is shown at, with scale 1.", s.y));
            if (H * s.y < 0.04f || H * s.y > 1.2f)
                warn.Add("At this size it is not a bottle a hand holds: is the mesh in metres?");

            Bounds mb = liquid.sharedMesh.bounds;
            if (mb.size.y < Mathf.Max(mb.size.x, mb.size.z))
                warn.Add("The cavity is wider than it is tall. Its axis has to be the object's +Y (an FBX from " +
                         "Blender needs Y up, or Bake Axis Conversion in the model's import settings).");
            if (cav.wideAlongZ)
                warn.Add("The section is wider along Z than along X; the shaders take X as the wide side. " +
                         "Turn the mesh 90 degrees about Y.");

            int worst = -1;
            float worstRel = 0f;
            float aMax = 0f;
            for (int k = 0; k < Slices; k++) aMax = Mathf.Max(aMax, cav.area[k]);
            for (int k = 0; k < Slices; k++)
            {
                if (cav.area[k] < 0.01f * aMax) continue;
                float rel = cav.offAxis[k] / Mathf.Max(cav.radius[k], 1e-6f);
                if (rel > worstRel) { worstRel = rel; worst = k; }
            }
            if (worst >= 0)
            {
                float off = cav.offAxis[worst], y = cav.yStart + worst * cav.dy;
                string line = F("Axis: the cavity's centre strays {0:F2} mm from the Y axis at y {1:F4} ({2:F1} % of " +
                                "its radius there).", off * 1000f, y, worstRel * 100f);
                if (off > 0.0005f || worstRel > 0.02f)
                {
                    warn.Add(line + " The shaders take the axis as the cavity's centre line: centre the mesh on it.");
                    if (cav.nonRound > 0) section += " Off the axis a round section reads as an oval: centre it first.";
                }
                else sb.AppendLine(line);
            }
            sb.AppendLine(section);

            if (cav.openEdges > 0)
            {
                if (cav.openMinY > cav.y1 - 0.02f * H)
                    sb.AppendLine(F("Open at the top ({0} edges): fine, the slices below are closed.", cav.openEdges));
                else
                    warn.Add(F("The cavity has {0} open edges between y {1:F4} and {2:F4}: the slices through them " +
                               "are not closed and their areas are wrong. Close the mesh.", cav.openEdges, cav.openMinY, cav.openMaxY));
            }

            if (glass != null && glass.sharedMesh != null)
            {
                Matrix4x4 lw = liquid.transform.localToWorldMatrix, gw = glass.transform.localToWorldMatrix;
                float diff = 0f;
                for (int i = 0; i < 16; i++) diff = Mathf.Max(diff, Mathf.Abs(lw[i] - gw[i]));
                if (diff > 1e-4f)
                    warn.Add("The glass and the liquid sit in different object spaces. Both shaders solve the " +
                             "surface in their own, so give them the same position, rotation and scale.");

                int tag = StopperTag(glass.sharedMesh);
                sb.AppendLine(tag == 1
                    ? "Glass: a stopper tagged in uv2.x; _HasCap stays on."
                    : tag == 0
                        ? "Glass: no second UV channel, so no stopper; _HasCap goes off."
                        : tag == 2
                            ? "Glass: uv2.x is 0 everywhere, so no stopper; _HasCap goes off."
                            : "Glass: uv2 holds something other than a stopper tag (a lightmap unwrap?); _HasCap goes off.");

                float yAt;
                float clear = Clearance(cav, liquid, glass, tag == 1, out yAt);
                if (clear < float.MaxValue)
                {
                    string line = clear >= 0f
                        ? F("Clearance: the cavity's side comes within {0:F2} mm of the glass, at y {1:F4}.", clear * 1000f, yAt)
                        : F("Clearance: the cavity's side cuts {0:F2} mm into the glass, at y {1:F4}.", -clear * 1000f, yAt);
                    if (clear < MinClearance)
                        warn.Add(line + " Where they meet the two surfaces fight for depth and the glass shows a " +
                                 "pattern; inset the cavity there.");
                    else sb.AppendLine(line);
                }
            }
            else sb.AppendLine("No glass given: its object space, stopper tag and clearance are not checked.");

            foreach (string w in warn) sb.AppendLine("WARNING: " + w);
            return cav;
        }

        /// <summary>
        /// 1: uv2.x is a clean 0/1 stopper tag with some 1s; 0: no uv2; 2: uv2.x is 0
        /// everywhere; -1: uv2 holds something else.
        /// </summary>
        private static int StopperTag(Mesh m)
        {
            List<Vector2> uv = new List<Vector2>();
            m.GetUVs(1, uv);
            if (uv.Count != m.vertexCount || uv.Count == 0) return 0;
            int tagged = 0;
            foreach (Vector2 u in uv)
            {
                if (Mathf.Abs(u.x) < 1e-3f) continue;
                if (Mathf.Abs(u.x - 1f) < 1e-3f) { tagged++; continue; }
                return -1;
            }
            return tagged > 0 ? 1 : 2;
        }

        /// <summary>
        /// The least distance, along any direction out from the axis, between the cavity and
        /// the innermost glass surface at the same height (the stopper left out).
        /// </summary>
        private static float Clearance(Cavity cav, MeshFilter liquid, MeshFilter glass, bool skipStopper, out float yAt)
        {
            yAt = 0f;
            Mesh gm = glass.sharedMesh;
            Matrix4x4 m = liquid.transform.worldToLocalMatrix * glass.transform.localToWorldMatrix;
            Vector3[] v = gm.vertices;
            for (int i = 0; i < v.Length; i++) v[i] = m.MultiplyPoint3x4(v[i]);
            int[] tri = gm.triangles;
            bool[] skip = null;
            if (skipStopper)
            {
                List<Vector2> uv = new List<Vector2>();
                gm.GetUVs(1, uv);
                skip = new bool[tri.Length / 3];
                for (int t = 0; t + 2 < tri.Length; t += 3)
                    skip[t / 3] = uv[tri[t]].x > 0.5f || uv[tri[t + 1]].x > 0.5f || uv[tri[t + 2]].x > 0.5f;
            }
            float[,] binMin = new float[Slices, Bins];
            for (int k = 0; k < Slices; k++) for (int b = 0; b < Bins; b++) binMin[k, b] = float.MaxValue;
            Slice(v, tri, skip, cav.yStart, cav.dy, Slices, null, binMin);
            // the side walls only: where the cavity closes, its floor and mouth face the glass
            // along Y, which a radial distance does not measure
            float margin = Mathf.Max(0.01f * (cav.y1 - cav.y0), 0.0005f);
            float best = float.MaxValue;
            for (int k = 0; k < Slices; k++)
            {
                float y = cav.yStart + k * cav.dy;
                if (y < cav.y0 + margin || y > cav.y1 - margin) continue;
                for (int b = 0; b < Bins; b++)
                {
                    if (cav.binMax[k, b] < 0f || binMin[k, b] == float.MaxValue) continue;
                    float c = binMin[k, b] - cav.binMax[k, b];
                    if (c < best) { best = c; yAt = cav.yStart + k * cav.dy; }
                }
            }
            return best;
        }

        // ------------------------------------------------------------- measuring

        /// <summary>Slices the mesh up its Y axis and fits each section.</summary>
        public static Cavity Measure(Mesh mesh, out string error)
        {
            error = null;
            Vector3[] v;
            int[] tri;
            try
            {
                v = mesh.vertices;
                tri = mesh.triangles;
            }
            catch (Exception e)
            {
                error = "the mesh cannot be read (" + e.Message + "); tick Read/Write in the model's import settings.";
                return null;
            }
            if (v.Length < 3 || tri.Length < 3)
            {
                error = "the mesh is empty.";
                return null;
            }
            float y0 = float.MaxValue, y1 = float.MinValue;
            foreach (Vector3 p in v) { y0 = Mathf.Min(y0, p.y); y1 = Mathf.Max(y1, p.y); }
            if (y1 - y0 <= 1e-6f)
            {
                error = "the mesh is flat along Y.";
                return null;
            }

            Cavity c = new Cavity();
            c.y0 = y0;
            c.y1 = y1;
            c.dy = (y1 - y0) / Slices;
            c.yStart = y0 + 0.5f * c.dy;
            c.area = new float[Slices];
            c.radius = new float[Slices];
            c.exponent = new float[Slices];
            c.aspect = new float[Slices];
            c.offAxis = new float[Slices];
            c.binMax = new float[Slices, Bins];
            for (int k = 0; k < Slices; k++) for (int b = 0; b < Bins; b++) c.binMax[k, b] = -1f;
            Acc[] acc = Slice(v, tri, null, c.yStart, c.dy, Slices, c.binMax, null);

            bool[] ok = new bool[Slices];
            int good = 0;
            for (int k = 0; k < Slices; k++)
            {
                double a2 = acc[k].area2;
                float A = (float)(Math.Abs(a2) * 0.5);
                float ax = acc[k].maxAbsX, az = acc[k].maxAbsZ;
                if (A <= 0f || ax <= 0f || az <= 0f) continue;
                ok[k] = true;
                good++;
                c.area[k] = A;
                c.offAxis[k] = (float)Math.Sqrt(Sq(acc[k].cx / (3.0 * a2)) + Sq(acc[k].cz / (3.0 * a2)));
                float asp = az / ax;
                float n = InverseSuperFactor(A / (4f * ax * az));
                if (n < 2.2f && Mathf.Abs(asp - 1f) < 0.03f)
                {
                    c.radius[k] = acc[k].maxR;
                    c.exponent[k] = 2f;
                    c.aspect[k] = 1f;
                }
                else
                {
                    c.nonRound++;
                    if (asp > 1.03f) c.wideAlongZ = true;
                    c.radius[k] = ax;
                    c.exponent[k] = n;
                    c.aspect[k] = Mathf.Min(asp, 1f);
                }
            }
            if (good == 0)
            {
                error = "no slice across Y closes a section: is +Y the cavity's axis, and is the mesh closed?";
                return null;
            }
            // a slice that closed nothing (a flat cap exactly at its height) takes its neighbour's section
            for (int k = 0; k < Slices; k++)
            {
                if (ok[k]) continue;
                int j = 1;
                while (true)
                {
                    if (k - j >= 0 && ok[k - j]) { CopySlice(c, k - j, k); break; }
                    if (k + j < Slices && ok[k + j]) { CopySlice(c, k + j, k); break; }
                    j++;
                }
            }
            for (int k = 0; k < Slices; k++)
            {
                c.rMax = Mathf.Max(c.rMax, c.radius[k]);
                c.volume += (double)c.area[k] * c.dy;
            }
            OpenEdges(v, tri, out c.openEdges, out c.openMinY, out c.openMaxY);
            return c;
        }

        private static void CopySlice(Cavity c, int from, int to)
        {
            c.area[to] = c.area[from];
            c.radius[to] = c.radius[from];
            c.exponent[to] = c.exponent[from];
            c.aspect[to] = c.aspect[from];
            c.offAxis[to] = c.offAxis[from];
        }

        /// <summary>
        /// Cuts every triangle that straddles a slice height (a vertex above it, one at or
        /// below) and orients the cut by the face normal, so all of a slice's segments run the
        /// same way round and their shoelace terms add up to its area and centroid without
        /// being chained into loops. binMax / binMin, when given, take the furthest / nearest
        /// point from the axis per angle bin.
        /// </summary>
        private static Acc[] Slice(Vector3[] v, int[] tri, bool[] skip, float yStart, float dy, int count,
            float[,] binMax, float[,] binMin)
        {
            Acc[] acc = new Acc[count];
            for (int t = 0; t + 2 < tri.Length; t += 3)
            {
                if (skip != null && skip[t / 3]) continue;
                Vector3 a = v[tri[t]], b = v[tri[t + 1]], c = v[tri[t + 2]];
                float lo = Mathf.Min(a.y, Mathf.Min(b.y, c.y)), hi = Mathf.Max(a.y, Mathf.Max(b.y, c.y));
                if (hi <= lo) continue;
                int k0 = Mathf.Max(0, Mathf.FloorToInt((lo - yStart) / dy) - 1);
                int k1 = Mathf.Min(count - 1, Mathf.CeilToInt((hi - yStart) / dy) + 1);
                double nx = (double)(b.y - a.y) * (c.z - a.z) - (double)(b.z - a.z) * (c.y - a.y);
                double nz = (double)(b.x - a.x) * (c.y - a.y) - (double)(b.y - a.y) * (c.x - a.x);
                for (int k = k0; k <= k1; k++)
                {
                    float y = yStart + k * dy;
                    int found = 0;
                    float x0 = 0f, z0 = 0f, x1 = 0f, z1 = 0f;
                    Cut(a, b, y, ref found, ref x0, ref z0, ref x1, ref z1);
                    Cut(b, c, y, ref found, ref x0, ref z0, ref x1, ref z1);
                    Cut(c, a, y, ref found, ref x0, ref z0, ref x1, ref z1);
                    if (found != 2) continue;
                    if ((x1 - x0) * -nz + (z1 - z0) * nx < 0.0)
                    {
                        float tx = x0, tz = z0;
                        x0 = x1; z0 = z1; x1 = tx; z1 = tz;
                    }
                    double cr = (double)x0 * z1 - (double)x1 * z0;
                    acc[k].area2 += cr;
                    acc[k].cx += (x0 + x1) * cr;
                    acc[k].cz += (z0 + z1) * cr;
                    acc[k].maxAbsX = Mathf.Max(acc[k].maxAbsX, Mathf.Max(Mathf.Abs(x0), Mathf.Abs(x1)));
                    acc[k].maxAbsZ = Mathf.Max(acc[k].maxAbsZ, Mathf.Max(Mathf.Abs(z0), Mathf.Abs(z1)));
                    acc[k].maxR = Mathf.Max(acc[k].maxR, Mathf.Max(Mathf.Sqrt(x0 * x0 + z0 * z0), Mathf.Sqrt(x1 * x1 + z1 * z1)));
                    if (binMax == null && binMin == null) continue;
                    float span = Mathf.Abs(Mathf.DeltaAngle(Mathf.Atan2(z0, x0) * Mathf.Rad2Deg, Mathf.Atan2(z1, x1) * Mathf.Rad2Deg));
                    int n = Mathf.Clamp(Mathf.CeilToInt(span / 2f), 1, 64) + 1;
                    for (int j = 0; j < n; j++)
                    {
                        float f = j / (float)(n - 1);
                        float x = x0 + (x1 - x0) * f, z = z0 + (z1 - z0) * f;
                        float r = Mathf.Sqrt(x * x + z * z);
                        int bin = (int)((Mathf.Atan2(z, x) / (2f * Mathf.PI) + 0.5f) * Bins) % Bins;
                        if (binMax != null && r > binMax[k, bin]) binMax[k, bin] = r;
                        if (binMin != null && r < binMin[k, bin]) binMin[k, bin] = r;
                    }
                }
            }
            return acc;
        }

        private static void Cut(Vector3 p, Vector3 q, float y, ref int found, ref float x0, ref float z0, ref float x1, ref float z1)
        {
            if ((p.y > y) == (q.y > y)) return;
            float t = (y - p.y) / (q.y - p.y);
            float x = p.x + (q.x - p.x) * t, z = p.z + (q.z - p.z) * t;
            if (found == 0) { x0 = x; z0 = z; }
            else { x1 = x; z1 = z; }
            found++;
        }

        /// <summary>Edges used by one triangle only, with the vertices welded by position.</summary>
        private static void OpenEdges(Vector3[] v, int[] tri, out int open, out float minY, out float maxY)
        {
            Dictionary<Vector3Int, int> ids = new Dictionary<Vector3Int, int>();
            int[] w = new int[v.Length];
            for (int i = 0; i < v.Length; i++)
            {
                Vector3Int key = new Vector3Int(Mathf.RoundToInt(v[i].x * 1e5f), Mathf.RoundToInt(v[i].y * 1e5f),
                    Mathf.RoundToInt(v[i].z * 1e5f));
                int id;
                if (!ids.TryGetValue(key, out id)) { id = ids.Count; ids[key] = id; }
                w[i] = id;
            }
            Dictionary<long, int> uses = new Dictionary<long, int>();
            Dictionary<long, float> ys = new Dictionary<long, float>();
            for (int t = 0; t + 2 < tri.Length; t += 3)
            {
                for (int e = 0; e < 3; e++)
                {
                    int i = tri[t + e], j = tri[t + (e + 1) % 3];
                    int a = w[i], b = w[j];
                    if (a == b) continue;
                    long key = a < b ? ((long)a << 32) | (uint)b : ((long)b << 32) | (uint)a;
                    int u;
                    uses.TryGetValue(key, out u);
                    uses[key] = u + 1;
                    ys[key] = Mathf.Min(v[i].y, v[j].y);
                }
            }
            open = 0;
            minY = float.MaxValue;
            maxY = float.MinValue;
            foreach (KeyValuePair<long, int> kv in uses)
            {
                if (kv.Value != 1) continue;
                open++;
                minY = Mathf.Min(minY, ys[kv.Key]);
                maxY = Mathf.Max(maxY, ys[kv.Key]);
            }
        }

        private static float[] _superTable;

        /// <summary>The superellipse exponent whose area over 4ab is f, 2 (round) to 16.</summary>
        private static float InverseSuperFactor(float f)
        {
            if (_superTable == null)
            {
                _superTable = new float[141];
                for (int i = 0; i < _superTable.Length; i++) _superTable[i] = BottleProfileBake.SuperFactor(2f + i * 0.1f);
            }
            if (f <= _superTable[0]) return 2f;
            for (int i = 1; i < _superTable.Length; i++)
            {
                if (f > _superTable[i]) continue;
                float t = (f - _superTable[i - 1]) / Mathf.Max(_superTable[i] - _superTable[i - 1], 1e-9f);
                return 2f + (i - 1 + t) * 0.1f;
            }
            return 16f;
        }

        // --------------------------------------------------------------- helpers

        private static List<Material> Materials(MeshFilter f, string shaderPrefix)
        {
            List<Material> list = new List<Material>();
            MeshRenderer r = f != null ? f.GetComponent<MeshRenderer>() : null;
            if (r == null) return list;
            foreach (Material m in r.sharedMaterials)
                if (m != null && m.shader != null && m.shader.name.StartsWith(shaderPrefix, StringComparison.Ordinal)
                    && !list.Contains(m))
                    list.Add(m);
            return list;
        }

        private static List<Material> Concat(List<Material> a, List<Material> b)
        {
            List<Material> l = new List<Material>(a);
            foreach (Material m in b) if (!l.Contains(m)) l.Add(m);
            return l;
        }

        /// <summary>The package's folder ("Packages/de.ott-labs.ott-bottleshader/" or where it is embedded).</summary>
        private static string PackageRoot()
        {
            Shader s = Shader.Find("OTT Labs/Bottle Glass PC");
            string p = s != null ? AssetDatabase.GetAssetPath(s) : "";
            int i = p.LastIndexOf("/Shaders/", StringComparison.Ordinal);
            return i > 0 ? p.Substring(0, i + 1) : null;
        }

        private static string DefaultPath(MeshFilter liquid)
        {
            if (liquid == null || liquid.sharedMesh == null) return "";
            string p = AssetDatabase.GetAssetPath(liquid.sharedMesh);
            string dir = string.IsNullOrEmpty(p) ? "Assets" : Path.GetDirectoryName(p).Replace('\\', '/');
            string root = PackageRoot();
            if (!dir.StartsWith("Assets", StringComparison.Ordinal)
                || (root != null && (dir + "/").StartsWith(root, StringComparison.Ordinal)))
                dir = "Assets";
            string name = liquid.sharedMesh.name;
            foreach (char ch in Path.GetInvalidFileNameChars()) name = name.Replace(ch, '_');
            return dir + "/" + name + " Profile.asset";
        }

        private static MeshFilter Find(string path)
        {
            GameObject go = GameObject.Find(path);
            return go != null ? go.GetComponent<MeshFilter>() : null;
        }

        private static double Sq(double x) { return x * x; }

        private static string F(string format, params object[] args)
        {
            return string.Format(CultureInfo.InvariantCulture, format, args);
        }
    }
}
