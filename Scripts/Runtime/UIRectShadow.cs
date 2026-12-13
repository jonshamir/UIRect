using System;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Serialization;

namespace UIRect
{
    /// <summary>
    /// One shadow of a UIRect, outer (drop shadow / glow) or inner (inset). An element holds any
    /// number of these in a list; each entry becomes one extra quad in the mesh. Following the CSS
    /// box-shadow convention, list index 0 is visually topmost.
    /// </summary>
    [Serializable]
    public struct UIRectShadow
    {
        /// <summary>Inset shadow drawn inside the shape (CSS <c>box-shadow: inset</c>) instead of behind it.</summary>
        public bool isInner;
        public Color color;

        /// <summary>Blur radius.</summary>
        [Min(0)] public float size;

        /// <summary>
        /// Spread, CSS semantics: grows (or, negative, shrinks) the shadow's box by this much on every
        /// side. For inner shadows a positive spread shrinks the hole, as CSS <c>inset</c> does.
        /// </summary>
        public float spread { get => _spread; set => _spread = value; }

        // Serialized under a new name so pre-0.3 data, whose `spread` grew the box by only half the value
        // per side, binds to _legacySpread instead and can be converted (see UIRectShadowMigration.MigrateSpread).
        [SerializeField, Tooltip("Grows the shadow by this much on every side (CSS spread). Negative shrinks it.")]
        internal float _spread;
        [SerializeField, HideInInspector, FormerlySerializedAs("spread")]
        internal float _legacySpread;

        public Vector3 offset;

        // Struct field initializers aren't available on this C# version, so new entries start here.
        public static UIRectShadow Default => new UIRectShadow
        {
            color = new Color(0, 0, 0, 0.5f),
            size = 10,
            offset = new Vector3(0, -5, 0),
        };

        /// <summary>A shadow with no blur, no spread, and no offset draws nothing and is skipped by the renderer.</summary>
        public bool IsVisible => size > 0 || spread != 0 || offset != Vector3.zero;

        public static UIRectShadow Lerp(in UIRectShadow a, in UIRectShadow b, float t) => new UIRectShadow
        {
            isInner = b.isInner, // no lerp for bool: the target value wins
            color = Color.LerpUnclamped(a.color, b.color, t),
            size = Mathf.LerpUnclamped(a.size, b.size, t),
            spread = Mathf.LerpUnclamped(a.spread, b.spread, t),
            offset = Vector3.LerpUnclamped(a.offset, b.offset, t),
        };
    }

    /// <summary>
    /// Converts the pre-list serialized fields (single outer shadow) into <c>shadows</c> list
    /// entries. Public so the runtime tests can exercise it directly.
    /// </summary>
    public static class UIRectShadowMigration
    {
        /// <summary>
        /// Idempotent: <paramref name="hasShadow"/> itself is the guard — it is cleared in memory on
        /// migration and persisted as false on the next save, so the conversion never re-runs.
        /// </summary>
        public static void Migrate(ref bool hasShadow, Color color, float size, float spread,
            Vector3 offset, List<UIRectShadow> shadows)
        {
            if (!hasShadow)
                return;

            shadows.Insert(0, new UIRectShadow
            {
                color = color,
                size = size,
                spread = spread * 0.5f, // legacy units: see MigrateSpread
                offset = offset,
            });
            hasShadow = false;
        }

        /// <summary>
        /// Converts spreads saved before 0.3, which grew the shadow by half their value per side, to CSS
        /// units (the full value per side), halving them so saved scenes look the same. Old data's
        /// <c>spread</c> key binds to the hidden legacy field; it is cleared on conversion and persisted as 0
        /// on the next save, so this is idempotent. Shadows built in code never set the legacy field, so they
        /// are never touched.
        /// </summary>
        public static void MigrateSpread(List<UIRectShadow> shadows)
        {
            if (shadows == null)
                return;

            for (int i = 0; i < shadows.Count; i++)
            {
                UIRectShadow s = shadows[i];
                if (s._legacySpread == 0)
                    continue;
                s._spread = s._legacySpread * 0.5f;
                s._legacySpread = 0;
                shadows[i] = s;
            }
        }

        /// <summary>Test hook: a shadow as pre-0.3 data deserializes, with its spread in the legacy field.</summary>
        internal static UIRectShadow WithLegacySpread(UIRectShadow s, float legacySpread)
        {
            s._spread = 0;
            s._legacySpread = legacySpread;
            return s;
        }
    }
}
