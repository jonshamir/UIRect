using System.IO;
using System.Text.RegularExpressions;
using NUnit.Framework;
using UnityEditor;
using UnityEngine;

namespace UIRect.Tests.Editor
{
    /// <summary>
    /// Loads real YAML written in the pre-0.3 format (shadow spread under the key <c>spread</c>, in
    /// half-size units) and checks the components convert it to CSS units, the way a saved scene or
    /// prefab is upgraded.
    /// </summary>
    public class UIRectSpreadMigrationTests
    {
        private const string PrefabPath = "Assets/__UIRectSpreadMigrationTest.prefab";

        [TearDown]
        public void TearDown() => AssetDatabase.DeleteAsset(PrefabPath);

        // Saves a prefab with one shadow, rewrites it as pre-0.3 data with the given legacy spread,
        // reimports it and returns the loaded root.
        private static GameObject LoadLegacyPrefab<T>(float legacySpread) where T : Component, IUIRect
        {
            var go = new GameObject("legacy", typeof(RectTransform), typeof(CanvasRenderer));
            try
            {
                var rect = go.AddComponent<T>();
                rect.Shadows.Add(UIRectShadow.Default);
                PrefabUtility.SaveAsPrefabAsset(go, PrefabPath);
            }
            finally
            {
                Object.DestroyImmediate(go);
            }

            string yaml = File.ReadAllText(PrefabPath);
            StringAssert.Contains("_legacySpread: 0", yaml, "Test setup: the legacy key must be serialized.");
            StringAssert.Contains("_spread: 0", yaml, "Test setup: the spread key must be serialized.");
            // Pre-0.3 files have a single `spread` key and neither of the new ones.
            yaml = Regex.Replace(yaml, @"^[ \t]*_legacySpread: 0\r?\n", "", RegexOptions.Multiline)
                       .Replace("_spread: 0", $"spread: {legacySpread}");
            File.WriteAllText(PrefabPath, yaml);

            AssetDatabase.ImportAsset(PrefabPath, ImportAssetOptions.ForceUpdate | ImportAssetOptions.ForceSynchronousImport);
            return AssetDatabase.LoadAssetAtPath<GameObject>(PrefabPath);
        }

        [Test]
        public void UIRectImage_LegacySpread_IsHalvedOnLoad()
        {
            var loaded = LoadLegacyPrefab<UIRectImage>(12f).GetComponent<UIRectImage>();

            Assert.AreEqual(1, loaded.shadows.Count);
            Assert.AreEqual(6f, loaded.shadows[0].spread, "Pre-0.3 spread grew the box by half its value per side.");
        }

        [Test]
        public void UIRectRawImage_LegacySpread_IsHalvedOnLoad()
        {
            var loaded = LoadLegacyPrefab<UIRectRawImage>(12f).GetComponent<UIRectRawImage>();

            Assert.AreEqual(1, loaded.shadows.Count);
            Assert.AreEqual(6f, loaded.shadows[0].spread, "Pre-0.3 spread grew the box by half its value per side.");
        }

        [Test]
        public void MigratedPrefab_SavedAndReloaded_IsNotHalvedAgain()
        {
            var root = LoadLegacyPrefab<UIRectImage>(12f);
            PrefabUtility.SavePrefabAsset(root);

            AssetDatabase.ImportAsset(PrefabPath, ImportAssetOptions.ForceUpdate | ImportAssetOptions.ForceSynchronousImport);
            var reloaded = AssetDatabase.LoadAssetAtPath<GameObject>(PrefabPath).GetComponent<UIRectImage>();

            Assert.AreEqual(6f, reloaded.shadows[0].spread, "The cleared legacy field must stop a second halving.");
            StringAssert.Contains("_legacySpread: 0", File.ReadAllText(PrefabPath));
        }
    }
}
