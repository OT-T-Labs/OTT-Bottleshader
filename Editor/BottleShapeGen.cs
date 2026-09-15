// MIT License
//
// Copyright (c) 2026 Cyrie
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

using System.Collections.Generic;
using UnityEditor;
using UnityEngine;

namespace OTTLabs.Liquids.Editor
{
    /// <summary>
    /// Lathes bottle shapes from a radius profile: the glass (the outer surface with
    /// a cork stopper tagged in UV2 the way the crown cap is, so _CapOff removes it),
    /// the liquid cavity (the same profile inset by the wall, watertight, up to the
    /// mouth) and the profile texture both shaders read the vessel radius from in
    /// place of the longneck's analytic shoulder. The cross-section is a superellipse
    /// |x/R|^n + |z/(kR)|^n = 1 whose exponent n and aspect k can change with height,
    /// so a square body or a flat flask can carry a round neck.
    ///
    /// Every shape is a radius function of height plus a few knots where the surface
    /// creases; the meshes, the texture and the material numbers all come from that
    /// one function, so they cannot disagree about where the wall is.
    ///
    /// Developed by Cyrie.
    /// </summary>
    public static class BottleShapeGen
    {
        private const string Root = "Assets/OTT Labs/Liquids/";
        private const float Wall = 0.0025f;       // glass wall: the cavity is the profile inset by this
        private const float BaseT = 0.004f;       // glass under the cavity floor
        private const float NeckR = 0.009f;       // the default neck outside
        private const float LipH = 0.003f;
        private const float StopperH = 0.014f;    // cork standing above the lip
        private const float PlugDepth = 0.009f;   // cork inside the neck
        private const float Step = 0.0015f;       // ring spacing up the profile
        private const int LutWidth = 512;

        private class Shape
        {
            public string key;
            public float lipY;
            public float neckR = NeckR;                // neck outside; the bore is this less the wall
            public System.Func<float, float> radius;   // outer x half width at height y, base to lip, without the lip flare
            public System.Func<float, float> square;   // superellipse exponent at y (2 = round)
            public System.Func<float, float> aspect;   // z half width over the x one at y (1 = round)
            public float[] knots;                      // heights where the profile creases
            public int seg = 64;
        }

        private static float Sph(float y, float cy, float R)
        {
            float d = R * R - (y - cy) * (y - cy);
            return d > 0f ? Mathf.Sqrt(d) : 0f;
        }

        private static float Ell(float y, float cy, float a, float b)
        {
            float t = (y - cy) / b;
            float d = 1f - t * t;
            return d > 0f ? a * Mathf.Sqrt(d) : 0f;
        }

        private static float SMax(float a, float b, float k)
        {
            float h = Mathf.Clamp01(0.5f + 0.5f * (a - b) / k);
            return Mathf.Lerp(b, a, h) + k * h * (1f - h);
        }

        private static float Smooth(float e0, float e1, float x)
        {
            float t = Mathf.Clamp01((x - e0) / (e1 - e0));
            return t * t * (3f - 2f * t);
        }

        /// <summary>A convex shoulder: a quarter ellipse from r0 at y0 down to r1 at y1.</summary>
        private static float Shoulder(float y, float y0, float y1, float r0, float r1)
        {
            float t = Mathf.Clamp01((y - y0) / (y1 - y0));
            return r1 + (r0 - r1) * Mathf.Sqrt(Mathf.Max(1f - t * t, 0f));
        }

        private static float Round(float y) { return 2f; }
        private static float One(float y) { return 1f; }

        private static List<Shape> Shapes()
        {
            List<Shape> list = new List<Shape>();

            // three spheres stacked, each smaller, the waists softened
            list.Add(new Shape
            {
                key = "Gourd", lipY = 0.152f, square = Round, aspect = One,
                radius = y =>
                {
                    float r = SMax(SMax(Sph(y, 0.026f, 0.031f), Sph(y, 0.078f, 0.025f), 0.004f),
                                   Sph(y, 0.118f, 0.019f), 0.004f);
                    return Mathf.Max(r, y > 0.12f ? NeckR : 0f);
                },
            });

            // a tall cone on a flat pedestal
            list.Add(new Shape
            {
                key = "Spire", lipY = 0.146f, square = Round, aspect = One, knots = new[] { 0.006f, 0.008f, 0.118f },
                radius = y =>
                {
                    if (y < 0.006f) return 0.030f;
                    if (y < 0.008f) return Mathf.Lerp(0.030f, 0.027f, (y - 0.006f) / 0.002f);
                    if (y < 0.118f) return Mathf.Lerp(0.027f, NeckR, (y - 0.008f) / 0.110f);
                    return NeckR;
                },
            });

            // an egg standing on its wider end
            list.Add(new Shape
            {
                key = "Hobnail", lipY = 0.138f, square = Round, aspect = One,
                radius = y => Mathf.Max(Ell(y, 0.050f, 0.029f, 0.062f), y > 0.10f ? NeckR : 0f),
            });

            // a square body that rounds off into the neck over the shoulder
            list.Add(new Shape
            {
                key = "Quilted", lipY = 0.136f, seg = 96, aspect = One, knots = new[] { 0.004f, 0.090f, 0.104f },
                radius = y =>
                {
                    if (y < 0.004f) return Mathf.Lerp(0.019f, 0.021f, y / 0.004f);
                    if (y < 0.090f) return 0.021f;
                    if (y < 0.104f) return Mathf.Lerp(0.021f, NeckR, Smooth(0.090f, 0.104f, y));
                    return NeckR;
                },
                square = y => Mathf.Lerp(8f, 2f, Smooth(0.088f, 0.104f, y)),
            });

            // a tapered body, a domed shoulder and a ball on the neck
            list.Add(new Shape
            {
                key = "Onion", lipY = 0.142f, square = Round, aspect = One, knots = new[] { 0.004f, 0.068f },
                radius = y =>
                {
                    float body;
                    if (y < 0.004f) body = Mathf.Lerp(0.021f, 0.023f, y / 0.004f);
                    else if (y < 0.068f) body = Mathf.Lerp(0.023f, 0.021f, (y - 0.004f) / 0.064f);
                    else body = Ell(y, 0.068f, 0.021f, 0.014f);
                    float r = Mathf.Max(body, Sph(y, 0.098f, 0.017f));
                    return Mathf.Max(r, y > 0.07f ? NeckR : 0f);
                },
            });

            // a flattened dome, a drum, a ridged band and a long neck
            list.Add(new Shape
            {
                key = "Turban", lipY = 0.150f, square = Round, aspect = One,
                knots = new[] { 0.030f, 0.058f, 0.060f, 0.092f, 0.094f },
                radius = y =>
                {
                    float r = Ell(y, 0.014f, 0.031f, 0.022f);
                    if (y >= 0.030f && y < 0.058f) r = Mathf.Max(r, 0.016f);
                    if (y >= 0.058f && y < 0.060f) r = Mathf.Max(r, Mathf.Lerp(0.016f, 0.013f, (y - 0.058f) / 0.002f));
                    if (y >= 0.060f && y < 0.092f) r = Mathf.Max(r, 0.013f);
                    if (y >= 0.092f && y < 0.094f) r = Mathf.Max(r, Mathf.Lerp(0.013f, NeckR, (y - 0.092f) / 0.002f));
                    if (y >= 0.094f) r = Mathf.Max(r, NeckR);
                    return r;
                },
            });

            // ---- the whisky bottles: still spirits, real sizes, corked ----

            // a square decanter with a heavy base and a short wide neck
            list.Add(new Shape
            {
                key = "Decanter", lipY = 0.172f, neckR = 0.013f, seg = 96, aspect = One,
                knots = new[] { 0.006f, 0.118f, 0.140f },
                radius = y =>
                {
                    if (y < 0.006f) return Mathf.Lerp(0.030f, 0.033f, y / 0.006f);
                    if (y < 0.118f) return 0.033f;
                    if (y < 0.140f) return Mathf.Lerp(0.033f, 0.013f, Smooth(0.118f, 0.140f, y));
                    return 0.013f;
                },
                square = y => Mathf.Lerp(8f, 2f, Smooth(0.116f, 0.140f, y)),
            });

            // the tall round Scotch bottle, sloping shoulders, a long neck
            list.Add(new Shape
            {
                key = "Scotch", lipY = 0.265f, neckR = 0.0135f, square = Round, aspect = One,
                knots = new[] { 0.005f, 0.165f, 0.205f },
                radius = y =>
                {
                    if (y < 0.005f) return Mathf.Lerp(0.035f, 0.037f, y / 0.005f);
                    if (y < 0.165f) return 0.037f;
                    if (y < 0.205f) return Shoulder(y, 0.165f, 0.205f, 0.037f, 0.0135f);
                    return 0.0135f;
                },
            });

            // a flat hip flask: a rounded rectangle 96 x 40 mm that rounds into its neck
            list.Add(new Shape
            {
                key = "Flask", lipY = 0.126f, neckR = 0.010f, seg = 96,
                knots = new[] { 0.004f, 0.092f, 0.112f },
                radius = y =>
                {
                    if (y < 0.004f) return Mathf.Lerp(0.045f, 0.048f, y / 0.004f);
                    if (y < 0.092f) return 0.048f;
                    if (y < 0.112f) return Mathf.Lerp(0.048f, 0.010f, Smooth(0.092f, 0.112f, y));
                    return 0.010f;
                },
                square = y => Mathf.Lerp(5f, 2f, Smooth(0.092f, 0.112f, y)),
                aspect = y => Mathf.Lerp(0.42f, 1f, Smooth(0.092f, 0.112f, y)),
            });

            // a squat round bottle with a rounded shoulder
            list.Add(new Shape
            {
                key = "Dumpy", lipY = 0.170f, neckR = 0.013f, square = Round, aspect = One,
                knots = new[] { 0.005f, 0.105f, 0.140f },
                radius = y =>
                {
                    if (y < 0.005f) return Mathf.Lerp(0.040f, 0.042f, y / 0.005f);
                    if (y < 0.105f) return 0.042f;
                    if (y < 0.140f) return Shoulder(y, 0.105f, 0.140f, 0.042f, 0.013f);
                    return 0.013f;
                },
            });
            return list;
        }

        [MenuItem("OTT Labs/Liquids/Rebuild Bottle Shapes")]
        public static void RebuildAll()
        {
            Debug.Log(BuildAll());
        }

        /// <summary>Builds every shape. Returns one line of material numbers per shape.</summary>
        public static string BuildAll()
        {
            System.Text.StringBuilder sb = new System.Text.StringBuilder();
            foreach (Shape s in Shapes()) sb.AppendLine(Build(s));
            AssetDatabase.SaveAssets();
            AssetDatabase.Refresh();
            return sb.ToString();
        }

        /// <summary>Builds the shapes named (space separated keys), or one.</summary>
        public static string Build(string keys)
        {
            System.Text.StringBuilder sb = new System.Text.StringBuilder();
            foreach (string key in keys.Split(' '))
            {
                bool found = false;
                foreach (Shape s in Shapes())
                {
                    if (s.key == key)
                    {
                        sb.AppendLine(Build(s));
                        found = true;
                    }
                }
                if (!found) sb.AppendLine("unknown shape: " + key);
            }
            AssetDatabase.SaveAssets();
            AssetDatabase.Refresh();
            return sb.ToString();
        }

        private static float Slope(Shape s, float y, float yMax)
        {
            const float h = 0.0004f;
            float a = Mathf.Max(y - h, 0f), b = Mathf.Min(y + h, yMax);
            return (s.radius(b) - s.radius(a)) / Mathf.Max(b - a, 1e-6f);
        }

        private static float Inner(Shape s, float y)
        {
            return Mathf.Max(s.radius(y) - Wall, 0.003f);
        }

        /// <summary>The cavity's aspect: the wall is inset in z as well as in x.</summary>
        private static float InnerAspect(Shape s, float y)
        {
            float r = s.radius(y);
            return Mathf.Clamp((s.aspect(y) * r - Wall) / Mathf.Max(r - Wall, 1e-4f), 0.1f, 1f);
        }

        private static List<float> Heights(Shape s, float y0, float y1)
        {
            SortedSet<float> ys = new SortedSet<float>();
            for (float y = y0; y < y1; y += Step) ys.Add(y);
            ys.Add(y1);
            if (s.knots != null)
            {
                foreach (float k in s.knots)
                {
                    if (k > y0 + 2e-4f && k < y1 - 2e-4f)
                    {
                        ys.Add(k - 1e-4f);
                        ys.Add(k + 1e-4f);
                    }
                }
            }
            return new List<float>(ys);
        }

        private static string Build(Shape s)
        {
            float H = s.lipY + StopperH;
            float yWall = s.lipY - LipH;
            float bore = s.neckR - Wall;
            float lipR = s.neckR + 0.002f;

            // ---- the glass ----
            Builder g = new Builder(s.seg);
            int cB = g.Vertex(Vector3.zero, Vector3.down, new Vector2(0.5f, 0f), 0f);
            int rB = g.Ring(0f, s.radius(0f), s.square(0f), s.aspect(0f), 0f, 0f, 0f, -1);
            g.Fan(rB, cB, false);

            int prev = -1;
            foreach (float y in Heights(s, 0f, yWall))
            {
                int ring = g.Ring(y, s.radius(y), s.square(y), s.aspect(y), Slope(s, y, yWall), y / H, 0f, 0);
                if (prev >= 0) g.Quad(prev, ring);
                prev = ring;
            }
            // the lip: a flare, a rounded top edge, the flat rim, and a window recessed
            // a hair below it that closes the mouth
            int l1 = g.Ring(yWall + 0.0008f, lipR, 2f, 1f, 0f, (yWall + 0.0008f) / H, 0f, -2);
            g.Quad(prev, l1);
            int l2 = g.Ring(s.lipY - 0.0006f, lipR, 2f, 1f, 0f, (s.lipY - 0.0006f) / H, 0f, 0);
            g.Quad(l1, l2);
            int l3 = g.Ring(s.lipY, lipR - 0.0006f, 2f, 1f, 0f, s.lipY / H, 0f, 2);
            g.Quad(l2, l3);
            int l4 = g.Ring(s.lipY, bore + 0.0003f, 2f, 1f, 0f, s.lipY / H, 0f, 1);
            g.Quad(l3, l4);
            int l5 = g.Ring(s.lipY - 0.0006f, bore + 0.0003f, 2f, 1f, 0f, s.lipY / H, 0f, 1);
            g.Quad(l4, l5);
            int cW = g.Vertex(new Vector3(0f, s.lipY - 0.0006f, 0f), Vector3.up, new Vector2(0.5f, s.lipY / H), 0f);
            g.Fan(l5, cW, true);

            // the cork: a plug down the bore, a head standing proud of the lip, tagged
            // so the shader's _CapOff shape key takes the whole of it away
            float yP = s.lipY - PlugDepth;
            float rP = bore - 0.0003f;
            float rH0 = bore + 0.0022f, rH1 = bore + 0.0032f;
            int cP = g.Vertex(new Vector3(0f, yP, 0f), Vector3.down, new Vector2(0.5f, yP / H), 1f);
            int p0 = g.Ring(yP, rP, 2f, 1f, 0f, yP / H, 1f, -1);
            g.Fan(p0, cP, false);
            int p1 = g.Ring(yP, rP, 2f, 1f, 0f, yP / H, 1f, 0);
            int p2 = g.Ring(s.lipY + 0.0004f, rP, 2f, 1f, 0f, (s.lipY + 0.0004f) / H, 1f, 0);
            g.Quad(p1, p2);
            int p3 = g.Ring(s.lipY + 0.0004f, rH0, 2f, 1f, 0f, (s.lipY + 0.0004f) / H, 1f, -1);
            g.Quad(p2, p3);
            int p4 = g.Ring(s.lipY + 0.0004f, rH0, 2f, 1f, 0f, (s.lipY + 0.0004f) / H, 1f, 0);
            float yT = s.lipY + StopperH;
            int p5 = g.Ring(yT - 0.0015f, rH1, 2f, 1f, -(rH1 - rH0) / (StopperH - 0.0019f), (yT - 0.0015f) / H, 1f, 0);
            g.Quad(p4, p5);
            int p6 = g.Ring(yT, rH0, 2f, 1f, 0f, yT / H, 1f, 2);
            g.Quad(p5, p6);
            int cS = g.Vertex(new Vector3(0f, yT + 0.0004f, 0f), Vector3.up, new Vector2(0.5f, 1f), 1f);
            g.Fan(p6, cS, true);
            g.Save(Root + "Meshes/" + s.key + " Glass.asset", true);

            // ---- the cavity ----
            Builder c = new Builder(s.seg);
            int cc0 = c.Vertex(new Vector3(0f, BaseT, 0f), Vector3.down, new Vector2(0.5f, 0f), 0f);
            int cr0 = c.Ring(BaseT, Inner(s, BaseT), s.square(BaseT), InnerAspect(s, BaseT), 0f, 0f, 0f, -1);
            c.Fan(cr0, cc0, false);
            prev = -1;
            float rMax = 0f;
            foreach (float y in Heights(s, BaseT, s.lipY))
            {
                float r = Inner(s, y);
                rMax = Mathf.Max(rMax, r);
                int ring = c.Ring(y, r, s.square(y), InnerAspect(s, y), Slope(s, y, s.lipY), (y - BaseT) / (s.lipY - BaseT), 0f, 0);
                if (prev >= 0) c.Quad(prev, ring);
                prev = ring;
            }
            int cr1 = c.Ring(s.lipY, Inner(s, s.lipY), s.square(s.lipY), InnerAspect(s, s.lipY), 0f, 1f, 0f, 1);
            c.Quad(prev, cr1);
            int cc1 = c.Vertex(new Vector3(0f, s.lipY, 0f), Vector3.up, new Vector2(0.5f, 1f), 0f);
            c.Fan(cr1, cc1, true);
            c.Save(Root + "Meshes/" + s.key + " Liquid.asset", false);

            // ---- the profile texture ----
            // R: cavity x half width / rMax over v; G: the highest v at which the cavity
            // is still at least u * rMax wide; B: superellipse exponent / 16; A: aspect
            Color[] px = new Color[LutWidth];
            float[] rad = new float[LutWidth];
            for (int i = 0; i < LutWidth; i++)
            {
                float t = i / (float)(LutWidth - 1);
                float y = Mathf.Lerp(BaseT, s.lipY, t);
                rad[i] = Inner(s, y) / rMax;
            }
            for (int i = 0; i < LutWidth; i++)
            {
                float t = i / (float)(LutWidth - 1);
                float y = Mathf.Lerp(BaseT, s.lipY, t);
                float want = i / (float)(LutWidth - 1);
                float top = 0f;
                int best = 0;
                for (int j = LutWidth - 1; j >= 0; j--)
                {
                    if (rad[j] >= want) { top = j / (float)(LutWidth - 1); break; }
                    if (rad[j] > rad[best]) best = j;
                    if (j == 0) top = best / (float)(LutWidth - 1);
                }
                px[i] = new Color(rad[i], top, Mathf.Clamp(s.square(y), 2f, 16f) / 16f, InnerAspect(s, y));
            }
            string texPath = Root + "Textures/Profile " + s.key + ".asset";
            Texture2D tex = AssetDatabase.LoadAssetAtPath<Texture2D>(texPath);
            if (tex == null)
            {
                tex = new Texture2D(LutWidth, 1, TextureFormat.RGBAHalf, false, true);
                tex.name = "Profile " + s.key;
                AssetDatabase.CreateAsset(tex, texPath);
            }
            else
            {
                tex.Reinitialize(LutWidth, 1, TextureFormat.RGBAHalf, false);
            }
            tex.wrapMode = TextureWrapMode.Clamp;
            tex.filterMode = FilterMode.Bilinear;
            tex.SetPixels(px);
            tex.Apply(false, false);
            EditorUtility.SetDirty(tex);

            // the collider radius: the furthest the outside gets from the axis
            float rOut = lipR;
            for (float y = 0f; y <= yWall; y += 0.0005f)
            {
                float n = s.square(y), k = s.aspect(y), r = s.radius(y);
                for (int a = 0; a <= 24; a++)
                {
                    float ang = a / 24f * Mathf.PI * 0.5f;
                    rOut = Mathf.Max(rOut, r * Builder.Shape(Mathf.Cos(ang), Mathf.Sin(ang), n, k));
                }
            }
            return string.Format(System.Globalization.CultureInfo.InvariantCulture,
                "{{\"key\":\"{0}\",\"boundsY\":[{1:F4},{2:F4},{3:F4}],\"projectY\":[0,{4:F4}],\"lipY\":{2:F4},\"height\":{4:F4},\"capsuleR\":{5:F4},\"glassVerts\":{6},\"liquidVerts\":{7}}}",
                s.key, BaseT, s.lipY, rMax, H, rOut, g.Count, c.Count);
        }

        /// <summary>Rings and fans on a superelliptic lathe, Unity winding, outward normals.</summary>
        private class Builder
        {
            private readonly int _seg;
            private readonly List<Vector3> _v = new List<Vector3>();
            private readonly List<Vector3> _n = new List<Vector3>();
            private readonly List<Vector2> _uv = new List<Vector2>();
            private readonly List<Vector2> _tag = new List<Vector2>();
            private readonly List<int> _t = new List<int>();

            public Builder(int seg) { _seg = seg; }
            public int Count { get { return _v.Count; } }

            /// <summary>The section's radius multiplier in the direction (cx, sz).</summary>
            public static float Shape(float cx, float sz, float n, float k)
            {
                if (n <= 2.001f && k >= 0.999f) return 1f;
                float ax = Mathf.Abs(cx), az = Mathf.Abs(sz);
                return Mathf.Pow(Mathf.Pow(ax, n) + Mathf.Pow(az, n) / Mathf.Pow(k, n), -1f / n);
            }

            public int Vertex(Vector3 p, Vector3 n, Vector2 uv, float tag)
            {
                _v.Add(p); _n.Add(n); _uv.Add(uv); _tag.Add(new Vector2(tag, 0f));
                return _v.Count - 1;
            }

            /// <summary>
            /// mode: 0 lateral from the profile slope, 1 up, -1 down, 2 lateral tilted
            /// up (a rounded top edge), -2 lateral tilted down (an underside flare).
            /// </summary>
            public int Ring(float y, float r, float n, float k, float slope, float v, float tag, int mode)
            {
                int start = _v.Count;
                for (int i = 0; i < _seg; i++)
                {
                    float a = i / (float)_seg * Mathf.PI * 2f;
                    float cx = Mathf.Cos(a), sz = Mathf.Sin(a);
                    float shape = Shape(cx, sz, n, k);
                    Vector2 lat = new Vector2(cx, sz);
                    if (shape != 1f)
                    {
                        // the curve's own normal: the gradient of |x|^n + |z / k|^n
                        float ax = Mathf.Abs(cx), az = Mathf.Abs(sz);
                        lat = new Vector2(Mathf.Sign(cx) * Mathf.Pow(ax, n - 1f),
                                          Mathf.Sign(sz) * Mathf.Pow(az, n - 1f) / Mathf.Pow(k, n)).normalized;
                    }
                    Vector3 nrm;
                    switch (mode)
                    {
                        case 1: nrm = Vector3.up; break;
                        case -1: nrm = Vector3.down; break;
                        case 2: nrm = (new Vector3(lat.x, 0f, lat.y) + Vector3.up).normalized; break;
                        case -2: nrm = (new Vector3(lat.x, 0f, lat.y) + Vector3.down * 0.6f).normalized; break;
                        default: nrm = new Vector3(lat.x, -slope * shape, lat.y).normalized; break;
                    }
                    float rr = r * shape;
                    _v.Add(new Vector3(cx * rr, y, sz * rr));
                    _n.Add(nrm);
                    _uv.Add(new Vector2(i / (float)_seg, v));
                    _tag.Add(new Vector2(tag, 0f));
                }
                return start;
            }

            public void Quad(int a, int b)
            {
                for (int i = 0; i < _seg; i++)
                {
                    int i1 = (i + 1) % _seg;
                    _t.Add(a + i); _t.Add(b + i); _t.Add(a + i1);
                    _t.Add(a + i1); _t.Add(b + i); _t.Add(b + i1);
                }
            }

            public void Fan(int ring, int centre, bool up)
            {
                for (int i = 0; i < _seg; i++)
                {
                    int i1 = (i + 1) % _seg;
                    if (up) { _t.Add(ring + i); _t.Add(centre); _t.Add(ring + i1); }
                    else { _t.Add(ring + i); _t.Add(ring + i1); _t.Add(centre); }
                }
            }

            public void Save(string path, bool withTag)
            {
                Mesh mesh = AssetDatabase.LoadAssetAtPath<Mesh>(path);
                bool fresh = mesh == null;
                if (fresh) mesh = new Mesh();
                mesh.Clear();
                mesh.indexFormat = _v.Count > 65000
                    ? UnityEngine.Rendering.IndexFormat.UInt32
                    : UnityEngine.Rendering.IndexFormat.UInt16;
                mesh.SetVertices(_v);
                mesh.SetNormals(_n);
                mesh.SetUVs(0, _uv);
                if (withTag) mesh.SetUVs(1, _tag);
                mesh.SetTriangles(_t, 0);
                mesh.RecalculateBounds();
                mesh.RecalculateTangents();
                if (fresh)
                {
                    mesh.name = System.IO.Path.GetFileNameWithoutExtension(path);
                    AssetDatabase.CreateAsset(mesh, path);
                }
                EditorUtility.SetDirty(mesh);
            }
        }
    }
}
