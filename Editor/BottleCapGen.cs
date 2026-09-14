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
    /// Adds a crown cap to the bottle glass mesh, tagged in UV2 so the shader can
    /// collapse it away. Idempotent: it strips any cap it added before and rebuilds,
    /// so it can be re-run after changing the numbers.
    ///
    /// The collapse is a shape key evaluated in the VERTEX SHADER, not a Unity blend
    /// shape, and that is deliberate. Blend shapes only play back on a
    /// SkinnedMeshRenderer, which transforms vertices through the bind pose: after
    /// that, v.vertex and unity_ObjectToWorld are no longer the object space the
    /// cylindrical label projection and the whole liquid surface solve are built on,
    /// and both would need the rest pose baked back out. A tag in UV2 plus a weight
    /// keeps the bottle a plain MeshRenderer, one draw, with the same per-instance
    /// MaterialPropertyBlock the rest of the state already travels on.
    ///
    /// Developed by Cyrie.
    /// </summary>
    public static class BottleCapGen
    {
        private const string MeshPath = "Assets/OTT Labs/Liquids/Meshes/Beer Bottle Glass.asset";
        private const int Flutes = 21;      // a real crown cap has 21
        private const int Ring = 84;        // 4 segments per flute

        [MenuItem("OTT Labs/Liquids/Rebuild Bottle Cap")]
        public static string Generate()
        {
            Mesh mesh = AssetDatabase.LoadAssetAtPath<Mesh>(MeshPath);
            if (mesh == null) return "mesh not found: " + MeshPath;

            int baseVerts = StripPreviousCap(mesh);

            List<Vector3> verts = new List<Vector3>(mesh.vertices);
            List<Vector3> norms = new List<Vector3>(mesh.normals);
            List<Vector2> uvs = new List<Vector2>(mesh.uv);
            List<Vector2> tag = new List<Vector2>();
            List<int> tris = new List<int>(mesh.triangles);
            for (int i = 0; i < verts.Count; i++) tag.Add(Vector2.zero);

            // fit the cap to whatever lip the bottle actually has
            float topY = float.MinValue;
            for (int i = 0; i < verts.Count; i++) topY = Mathf.Max(topY, verts[i].y);
            float lipR = 0f;
            for (int i = 0; i < verts.Count; i++)
            {
                if (verts[i].y > topY - 0.012f)
                {
                    lipR = Mathf.Max(lipR, new Vector2(verts[i].x, verts[i].z).magnitude);
                }
            }
            if (lipR <= 0f) return "could not measure the bottle lip";

            float rOut = lipR + 0.0013f;   // the cap sits over the lip, not on it
            float skirtBot = topY - 0.0085f;
            float crownY = topY + 0.0016f;
            float roll = 0.0007f;          // the rolled-over top edge

            int capBase = verts.Count;

            // Inward flange under the skirt. A real crown is crimped in under the
            // lip, and without it the skirt is an open zero-thickness tube: at the
            // rim you look straight through the wall and the cap reads as see
            // through in patches.
            AddRing(verts, norms, uvs, tag, lipR * 0.965f, skirtBot + 0.0010f, 0.0f, 0.0f, false, true);
            // skirt ring, fluted: a crown cap is crimped, so the radius ripples
            AddRing(verts, norms, uvs, tag, rOut, skirtBot, 0.1f, 0.055f, false, false);
            // top of the skirt, where it rolls over
            AddRing(verts, norms, uvs, tag, rOut, crownY - roll, 0.6f, 0.055f, false, false);
            // rolled edge, pulled in and turned upward
            AddRing(verts, norms, uvs, tag, rOut * 0.965f, crownY, 0.8f, 0.0f, true, false);

            int centreIdx = verts.Count;
            verts.Add(new Vector3(0f, crownY + 0.0004f, 0f));
            norms.Add(Vector3.up);
            uvs.Add(new Vector2(0.5f, 1f));
            tag.Add(Vector2.right);

            for (int band = 0; band < 3; band++)
            {
                int a0 = capBase + band * Ring;
                int b0 = a0 + Ring;
                for (int i = 0; i < Ring; i++)
                {
                    int i1 = (i + 1) % Ring;
                    tris.Add(a0 + i); tris.Add(b0 + i); tris.Add(a0 + i1);
                    tris.Add(a0 + i1); tris.Add(b0 + i); tris.Add(b0 + i1);
                }
            }
            int top0 = capBase + 3 * Ring;
            for (int i = 0; i < Ring; i++)
            {
                int i1 = (i + 1) % Ring;
                tris.Add(top0 + i); tris.Add(centreIdx); tris.Add(top0 + i1);
            }

            mesh.Clear();
            mesh.indexFormat = verts.Count > 65000
                ? UnityEngine.Rendering.IndexFormat.UInt32
                : UnityEngine.Rendering.IndexFormat.UInt16;
            mesh.SetVertices(verts);
            mesh.SetNormals(norms);
            mesh.SetUVs(0, uvs);
            mesh.SetUVs(1, tag);        // x = 1 on cap vertices, the shader's shape key
            mesh.SetTriangles(tris, 0);
            mesh.RecalculateBounds();
            mesh.RecalculateTangents();
            EditorUtility.SetDirty(mesh);
            AssetDatabase.SaveAssets();
            AssetDatabase.Refresh();

            return string.Format("cap added: {0} -> {1} verts, lipR {2:F4}, collapse point y {3:F4}",
                                 baseVerts, verts.Count, lipR, crownY);
        }

        /// <summary>
        /// Scales the liquid cavity mesh radially to a target radius. Idempotent: it
        /// measures what is there and scales to the target, so repeat calls settle
        /// rather than compound. Y is untouched, so the fill maths and _BoundsY.x/y
        /// stay valid; only _BoundsY.z and _NeckRadius move, and the return value
        /// reports what to set them to.
        ///
        /// The cavity has to sit just inside the glass or the gap between the two
        /// silhouettes reads as the wall thickness, and a 12% inset on a 31 mm bottle
        /// is a 4 mm wall.
        /// </summary>
        public static string SetLiquidRadius(float targetR)
        {
            const string liquidPath = "Assets/OTT Labs/Liquids/Meshes/Beer Bottle Liquid.asset";
            Mesh mesh = AssetDatabase.LoadAssetAtPath<Mesh>(liquidPath);
            if (mesh == null) return "mesh not found: " + liquidPath;

            Vector3[] v = mesh.vertices;
            float cur = 0f;
            for (int i = 0; i < v.Length; i++)
            {
                cur = Mathf.Max(cur, new Vector2(v[i].x, v[i].z).magnitude);
            }
            if (cur <= 1e-6f) return "cavity has no radius to scale";

            float k = targetR / cur;
            for (int i = 0; i < v.Length; i++)
            {
                v[i] = new Vector3(v[i].x * k, v[i].y, v[i].z * k);
            }
            mesh.vertices = v;
            mesh.RecalculateNormals();
            mesh.RecalculateBounds();
            mesh.RecalculateTangents();
            EditorUtility.SetDirty(mesh);
            AssetDatabase.SaveAssets();
            AssetDatabase.Refresh();

            return string.Format("cavity {0:F4} -> {1:F4} (x{2:F4}); set _BoundsY.z = {1:F4}, scale _NeckRadius by {2:F4}",
                                 cur, targetR, k);
        }

        /// <summary>
        /// Raises the top of the liquid cavity to a given object Y, by moving the
        /// vertices that currently sit at the top. Idempotent. The cavity has to
        /// reach the bottle's mouth: a bore that stops short leaves the pour ending
        /// before the lid whenever the bottle is on its side and the liquid runs its
        /// length. Set _BoundsY.y to the same value on BOTH materials afterwards.
        /// </summary>
        public static string SetCavityTop(float newTop)
        {
            const string liquidPath = "Assets/OTT Labs/Liquids/Meshes/Beer Bottle Liquid.asset";
            Mesh mesh = AssetDatabase.LoadAssetAtPath<Mesh>(liquidPath);
            if (mesh == null) return "mesh not found: " + liquidPath;

            Vector3[] v = mesh.vertices;
            float topY = float.MinValue;
            for (int i = 0; i < v.Length; i++) topY = Mathf.Max(topY, v[i].y);

            int moved = 0;
            for (int i = 0; i < v.Length; i++)
            {
                if (v[i].y > topY - 0.0005f)
                {
                    v[i] = new Vector3(v[i].x, newTop, v[i].z);
                    moved++;
                }
            }
            mesh.vertices = v;
            mesh.RecalculateNormals();
            mesh.RecalculateBounds();
            mesh.RecalculateTangents();
            EditorUtility.SetDirty(mesh);
            AssetDatabase.SaveAssets();
            AssetDatabase.Refresh();

            return string.Format("cavity top {0:F4} -> {1:F4} ({2} verts); set _BoundsY.y = {1:F4}",
                                 topY, newTop, moved);
        }

        private static void AddRing(List<Vector3> verts, List<Vector3> norms, List<Vector2> uvs,
                                    List<Vector2> tag, float r, float y, float v, float flute,
                                    bool tiltUp, bool faceDown)
        {
            for (int i = 0; i < Ring; i++)
            {
                float a = (float)i / Ring * Mathf.PI * 2f;
                // Flutes bulge OUTWARD only. Modulating the radius symmetrically
                // puts the valleys inside the base radius, and the clearance left
                // over the lip is then smaller than the two meshes' facets differ
                // by, so the neck pokes through the cap and it reads as full of
                // holes. This way rOut is the floor, not the mean.
                float rr = r * (1f + flute * (0.5f + 0.5f * Mathf.Cos(a * Flutes)));
                Vector3 n = new Vector3(Mathf.Cos(a), 0f, Mathf.Sin(a));
                verts.Add(new Vector3(n.x * rr, y, n.z * rr));
                norms.Add(faceDown ? Vector3.down : (tiltUp ? (n + Vector3.up).normalized : n));
                uvs.Add(new Vector2((float)i / Ring, v));
                tag.Add(Vector2.right);
            }
        }

        /// <summary>
        /// Drops any previously generated cap, which is exactly the vertices tagged
        /// in UV2. Returns the surviving vertex count.
        /// </summary>
        private static int StripPreviousCap(Mesh mesh)
        {
            Vector2[] tag = mesh.uv2;
            if (tag == null || tag.Length != mesh.vertexCount) return mesh.vertexCount;

            int firstTagged = mesh.vertexCount;
            for (int i = 0; i < tag.Length; i++)
            {
                if (tag[i].x > 0.5f) { firstTagged = i; break; }
            }
            if (firstTagged >= mesh.vertexCount) return mesh.vertexCount;

            Vector3[] v = mesh.vertices;
            Vector3[] n = mesh.normals;
            Vector2[] u = mesh.uv;
            int[] t = mesh.triangles;

            List<int> keep = new List<int>();
            for (int i = 0; i < t.Length; i += 3)
            {
                if (t[i] < firstTagged && t[i + 1] < firstTagged && t[i + 2] < firstTagged)
                {
                    keep.Add(t[i]); keep.Add(t[i + 1]); keep.Add(t[i + 2]);
                }
            }

            mesh.Clear();
            mesh.SetVertices(new List<Vector3>(Trim(v, firstTagged)));
            mesh.SetNormals(new List<Vector3>(Trim(n, firstTagged)));
            mesh.SetUVs(0, new List<Vector2>(Trim(u, firstTagged)));
            mesh.SetTriangles(keep, 0);
            return firstTagged;
        }

        private static T[] Trim<T>(T[] src, int count)
        {
            T[] dst = new T[count];
            System.Array.Copy(src, dst, Mathf.Min(count, src.Length));
            return dst;
        }
    }
}
