// MIT License - Copyright (c) 2026 Cyrie. See Shaders/Bottle Liquid PC.shader.
using System;
using UnityEditor;
using UnityEngine;

namespace OTTLabs.Liquids.Editor
{
    /// <summary>
    /// The profile texture the bottle shaders read as _ProfileTex, 512 wide, half float,
    /// linear, clamped. Shared by Profile from Mesh (a bottle of your own) and by the world
    /// project's BottleShapeGen (the package's lathed shapes), so both bake one table.
    ///
    /// Row 0 is the vessel profile: over v = (y - y0) / (y1 - y0), R the cavity's x half
    /// width over rMax, B the section's superellipse exponent / 16 and A its aspect (z half
    /// width over x); over u, G the highest v at which the cavity is still at least u * rMax
    /// wide (VesselTopFor). The shaders read row 0 only with _ProfileOn.
    ///
    /// Rows 1 and up are the VOLUME TABLE the fill plane is solved from, read whatever
    /// _ProfileOn says: over u = fill and v = tilt, from upright (row 1) to inverted (the
    /// last row), the height over the cavity centre, along the up the bottle is tilted
    /// against, of the horizontal plane that closes the volume the bottle holds at that
    /// fill, stored as (d / ext + 1) / 2 with ext the support half-extent of the bounding
    /// cylinder along that up, which is the normalisation PlaneOffsetFor undoes. G holds the
    /// share of the volume each column stands for (0 on the upright row of a height table).
    ///
    /// What "the volume the bottle holds at that fill" is, is the table's to say. A HEIGHT
    /// table (the package's bottles) takes fill as a fraction of the cavity's height
    /// upright, so the upright row is the identity and a gourd at 0.5 is half way up. A
    /// VOLUME table takes fill as a share of the volume, so a gourd at 0.5 is half full and
    /// a sip off the fill takes the same drink from the neck as from the body. The shaders
    /// read both the same way; the two materials of a bottle share the texture, so they
    /// cannot disagree about it.
    /// </summary>
    public static class BottleProfileBake
    {
        public const int Width = 512;
        public const int TiltRows = 64;   // tilt 0 to 180 degrees, a row each

        /// <summary>
        /// The texture's pixels, Width x (1 + TiltRows). radius is the cavity's x half width
        /// at a height in object units, exponent and aspect its section there; area, when
        /// given, is the section's measured area and replaces the superellipse's (a mesh's
        /// slices); rMax is what R is normalised by and the bounding cylinder's radius.
        /// check returns a line about the plane at fill 0.7 tilted 60 degrees.
        /// </summary>
        public static Color[] Bake(Func<float, float> radius, Func<float, float> exponent, Func<float, float> aspect,
            Func<float, float> area, float y0, float y1, float rMax, bool fillByVolume, out string check)
        {
            int H = 1 + TiltRows;
            Color[] px = new Color[Width * H];
            float[] rad = new float[Width];
            for (int i = 0; i < Width; i++)
            {
                float t = i / (float)(Width - 1);
                rad[i] = radius(Mathf.Lerp(y0, y1, t)) / rMax;
            }
            for (int i = 0; i < Width; i++)
            {
                float t = i / (float)(Width - 1);
                float y = Mathf.Lerp(y0, y1, t);
                float want = i / (float)(Width - 1);
                float top = 0f;
                int best = 0;
                for (int j = Width - 1; j >= 0; j--)
                {
                    if (rad[j] >= want) { top = j / (float)(Width - 1); break; }
                    if (rad[j] > rad[best]) best = j;
                    if (j == 0) top = best / (float)(Width - 1);
                }
                px[i] = new Color(rad[i], top, Mathf.Clamp(exponent(y), 2f, 16f) / 16f, aspect(y));
            }
            check = BakeVolumeRows(px, radius, exponent, aspect, area, y0, y1, rMax, fillByVolume);
            return px;
        }

        /// <summary>Creates or rewrites the texture asset at path with these pixels.</summary>
        public static Texture2D Write(string path, Color[] px, string name)
        {
            int H = px.Length / Width;
            Texture2D tex = AssetDatabase.LoadAssetAtPath<Texture2D>(path);
            if (tex == null)
            {
                tex = new Texture2D(Width, H, TextureFormat.RGBAHalf, false, true);
                tex.name = name;
                AssetDatabase.CreateAsset(tex, path);
            }
            else
            {
                tex.Reinitialize(Width, H, TextureFormat.RGBAHalf, false);
            }
            tex.wrapMode = TextureWrapMode.Clamp;
            tex.filterMode = FilterMode.Bilinear;
            tex.SetPixels(px);
            tex.Apply(false, false);
            EditorUtility.SetDirty(tex);
            return tex;
        }

        /// <summary>The area of |x/a|^n + |z/b|^n &lt;= 1 over 4ab, by Simpson on (1 - t^n)^(1/n).</summary>
        public static float SuperFactor(float n)
        {
            const int N = 200;
            double sum = 0;
            for (int i = 0; i <= N; i++)
            {
                double t = i / (double)N;
                double f = Math.Pow(Math.Max(1.0 - Math.Pow(t, n), 0.0), 1.0 / n);
                double w = (i == 0 || i == N) ? 1 : (i % 2 == 1 ? 4 : 2);
                sum += w * f;
            }
            return (float)(sum / (3.0 * N));
        }

        /// <summary>The fraction of a disc on the low side of a chord at signed offset t, in radii.</summary>
        private static float SegmentFraction(float t)
        {
            if (t <= -1f) return 0f;
            if (t >= 1f) return 1f;
            return 0.5f + (t * Mathf.Sqrt(1f - t * t) + Mathf.Asin(t)) / Mathf.PI;
        }

        /// <summary>
        /// Rows 1.. of the profile texture. The volume under a tilted plane is the section
        /// area integrated up the cavity, each section weighted by how much of it lies below
        /// the plane's trace, taken on the disc of the same area: exact wherever the section
        /// is constant across the trace, which is all of a body and half of a shoulder, and
        /// the same for a square or a flat section as for a round one there, since any
        /// centrally symmetric section covers the trace's two sides in equal measure.
        /// </summary>
        private static string BakeVolumeRows(Color[] px, Func<float, float> radius, Func<float, float> exponent,
            Func<float, float> aspect, Func<float, float> area, float y0, float y1, float rMax, bool fillByVolume)
        {
            const int Ny = 768, Nd = 1025;
            float[] ys = new float[Ny], A = new float[Ny], rEq = new float[Ny];
            float dy = (y1 - y0) / (Ny - 1);
            float lastN = -1f, factor = Mathf.PI / 4f;
            for (int k = 0; k < Ny; k++)
            {
                ys[k] = y0 + k * dy;
                if (area != null)
                {
                    A[k] = Mathf.Max(area(ys[k]), 0f);
                }
                else
                {
                    float r = radius(ys[k]);
                    float n = Mathf.Clamp(exponent(ys[k]), 2f, 16f);
                    if (Mathf.Abs(n - lastN) > 1e-4f) { factor = SuperFactor(n); lastN = n; }
                    A[k] = 4f * r * r * Mathf.Clamp(aspect(ys[k]), 0.05f, 1f) * factor;
                }
                rEq[k] = Mathf.Sqrt(A[k] / Mathf.PI);
            }
            // the upright volume below every height, on the same rectangle rule the tilted
            // integral uses, so the two agree to the sample and upright inverts to itself
            double[] cum = new double[Ny];
            cum[0] = A[0] * dy;
            for (int k = 1; k < Ny; k++) cum[k] = cum[k - 1] + A[k] * dy;
            float yc = 0.5f * (y0 + y1), Hh = 0.5f * (y1 - y0);
            double[] V = new double[Nd];
            string check = "";
            for (int row = 0; row < TiltRows; row++)
            {
                float theta = Mathf.PI * row / (TiltRows - 1);
                float s = Mathf.Sin(theta), c = Mathf.Cos(theta);
                float ext = Hh * Mathf.Abs(c) + rMax * Mathf.Abs(s);
                for (int m = 0; m < Nd; m++)
                {
                    float d = -ext + 2f * ext * m / (Nd - 1);
                    double v = 0;
                    if (s < 1e-4f)
                    {
                        // upright or on its head: the plane is a height and the cover a step
                        for (int k = 0; k < Ny; k++) if ((ys[k] - yc) * c <= d) v += A[k];
                    }
                    else
                    {
                        for (int k = 0; k < Ny; k++)
                        {
                            if (A[k] <= 0f) continue;
                            float xc = (d - (ys[k] - yc) * c) / s;
                            v += A[k] * SegmentFraction(xc / rEq[k]);
                        }
                    }
                    V[m] = v * dy;
                }
                for (int i = 0; i < Width; i++)
                {
                    float fill = i / (float)(Width - 1);
                    double target;
                    double lut;
                    if (row == 0 && !fillByVolume)
                    {
                        // upright is the identity by definition: fill is a height fraction
                        lut = fill;
                        target = 0;
                    }
                    else
                    {
                        if (fillByVolume)
                        {
                            target = fill * cum[Ny - 1];
                        }
                        else
                        {
                            double kf = fill * (Ny - 1);
                            int k0 = Mathf.Clamp((int)kf, 0, Ny - 2);
                            target = cum[k0] + (cum[k0 + 1] - cum[k0]) * (kf - k0);
                        }
                        int m = 0;
                        while (m < Nd - 2 && V[m + 1] < target) m++;
                        double frac = (V[m + 1] > V[m]) ? (target - V[m]) / (V[m + 1] - V[m]) : 0.0;
                        frac = Math.Max(0.0, Math.Min(1.0, frac));
                        double d = -ext + 2.0 * ext * (m + frac) / (Nd - 1);
                        lut = d / ext * 0.5 + 0.5;
                    }
                    px[(row + 1) * Width + i] = new Color((float)lut, (float)(target / cum[Ny - 1]), 0f, 1f);
                    if (row == 21 && i == 358)
                    {
                        // 60 degrees, fill 0.7: where the plane crosses the axis, by the table and by the cylinder rule,
                        // and where the upright row put it
                        double dNew = (lut * 2.0 - 1.0) * ext, dOld = (2.0 * fill - 1.0) * ext;
                        double up = yc + (px[Width + i].r * 2.0 - 1.0) * Hh;
                        check = string.Format(System.Globalization.CultureInfo.InvariantCulture,
                            "fill 0.7 at 60 deg crosses the axis at y {0:F1} mm (cylinder rule {1:F1} mm; upright {2:F1} mm)",
                            (yc + dNew / c) * 1000.0, (yc + dOld / c) * 1000.0, up * 1000.0);
                    }
                }
            }
            return check;
        }
    }
}
