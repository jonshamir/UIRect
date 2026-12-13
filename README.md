![Round your rectangles](Docs~/cover.png)

# UIRect

[![Unity 2021.3+](https://img.shields.io/badge/Unity-2021.3%2B-blue.svg)](https://unity.com/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE.md)

UIRect is a rounded rectangle-drawing library for Unity UI (a.k.a. uGUI)
UIRect extends the standard Image component with styling capabilities including rounded corners, borders, shadows, and animations.
- Basic UI features you would expect - fill, rounding, border, shadow, etc.
- High-quality, crisp antialiased edges at any size
- Performant, no external dependencies
- Custom editor for tweaking in Unity
- Scripting API loosely inspired by CSS

## Contents

- [Why is this needed?](#why-is-this-needed)
- [Features](#features)
- [Installation](#installation)
- [Editor](#editor)

- [Basic Usage](#basic-usage)
- [Animation](#animation)
- [Bevels](#bevels)
- [Masking](#masking)
- [Performance Notes](#performance-notes)
- [Compatibility](#compatibility)
- [Credits](#credits)

## Why is this needed?

Although Unity has been pushing [UI Toolkit](https://docs.unity3d.com/6000.1/Documentation/Manual/UIElements.html) as the main UI framework for Unity apps, uGUI remains widely used for its simplicity, familiarity and true 3D world-space support.
However, creating basic effects such as borders and rounded corners remains surprisingly difficult with multiple assets and libraries, some paid and some free, with various issues (Not all effects are supported, no proper antialiasing, performance issues, etc.)
This package attempts to fix this by creating a free and open source UI primitive to build on.

![Features: rounding, borders, shadows, bevels](Docs~/lineup.png)

## Features

- **Rounded Corners** - Independent control for each corner radius
- **Borders** - Customizable width, color, and alignment (inside, middle, outside)
- **Shadows** - Soft shadows with size, spread, offset, and color control
- **Bevels** - Parallax-mapped bevels with specular highlights
- **Smooth Animations** - Built-in animation system with custom easing curves
- **GPU-Accelerated** - All rendering done in shader for optimal performance
- **No Dependencies** - Pure Unity implementation, no third-party packages required
- **RawImage Variant** - `UIRectRawImage` for videos, RenderTextures, and other dynamic textures
- **Masking** - `UIRectMask` clips children to a rounded rect

![Aliasing artifacts on a plain rounded rect versus UIRect's antialiased edge](Docs~/aa.gif)

*Left: rounded rectangle displaying aliasing artifacts. Right: UIRect.*

## Installation

### Option 1: Unity Package Manager (Git URL)

1. Open Unity Package Manager (Window > Package Manager)
2. Click the `+` button and select "Add package from git URL..."
3. Enter: `https://github.com/jonshamir/UIRect.git`

### Option 2: Manual Installation

1. Clone or download this repository
2. Copy the repository folder into your project's `Packages` folder and rename it to `com.jonshamir.uirect`

### Getting Started

Add a `UIRectImage` component to any UI GameObject (replaces Unity's Image component), or use the menu: **GameObject > UI > UIRect**

## Editor

`UIRect` comes with a custom editor UI to easily tweak properties from the Unity inspector panel. All properties render
live in edit mode for easy previews.

<img src="Docs~/inspector.png" alt="The UIRectImage inspector" width="340">

## Basic Usage

### Adding UIRect to Your UI

```csharp
// UIRectImage extends Unity's Image component
UIRectImage rect = gameObject.AddComponent<UIRectImage>();

// Set basic properties
rect.fillColor = Color.blue;
rect.radius = new Vector4(20, 20, 20, 20); // All corners 20px
rect.borderWidth = 5;
rect.borderColor = Color.white;
```

### Styling with UIRectStyle

Use `UIRectStyle` to define and apply styles:

```csharp
UIRectStyle cardStyle = new UIRectStyle
{
    FillColor = Color.white,
    Radius = new Vector4(15, 15, 15, 15),
    BorderColor = new Color(0.8f, 0.8f, 0.8f),
    BorderWidth = 2,
    Shadows = new()
    {
        new()
        {
            color = new(0, 0, 0, 0.3f),
            size = 10,
            offset = new(0, -5, 0)
        }
    }
};

uiRect.Style = cardStyle;
```

An element can have any number of shadows, outer or inner (`isInner = true`, like CSS `box-shadow: inset`).
List index 0 is drawn topmost; outer shadows always render behind the fill and inner shadows on top of it.

Shadow values follow CSS `box-shadow`: `size` is the blur radius, and `spread` grows the shadow by that much
on every side. A negative spread shrinks it, which keeps a soft shadow tucked under the element (Tailwind's
`shadow-lg` is `offset = (0, -10, 0), size = 15, spread = -3`).

> **Upgrading from 0.2:** spread used to grow the shadow by half its value per side. Spreads saved in scenes
> and prefabs are converted automatically and look the same, but spreads set from code (`UIRectShadow`,
> `UIRectShadowStyle`) now render twice as large: halve them to keep the old look.

Any style attributes that are not included (or `null`) will not be overwritten, inspired by CSS.
All properties in `UIRectStyle` are nullable (`Color?`, `float?`, etc.), allowing partial style updates:

```csharp
// Only change the border, leave everything else unchanged
UIRectStyle borderUpdate = new UIRectStyle
{
    BorderWidth = 10,
    BorderColor = Color.red
    // All other properties remain as they were
};

uiRect.Style = borderUpdate;
```

## Animation
UIRect includes a built-in animation system that smoothly interpolates between styles without requiring an animation library.

### Simple Animation

```csharp
UIRectStyle hoverStyle = new UIRectStyle
{
    FillColor = Color.cyan,
    BorderWidth = 8,
    Shadows = new()
    {
        new()
        {
            color = new(0, 0, 0, 0.3f),
            size = 20,
            offset = new(0, -5, 0)
        }
    }
};

// Animate over 0.5 seconds with default easing
uiRect.AnimateTo(hoverStyle, 0.5f);
```

Shadows animate index-by-index: give the start and end styles a `Shadows` list of the same
length and matching entries interpolate. Extra entries fade in or out as the count changes.

Individual shadow props are optional, just like the top-level style members: any prop you leave
unset (e.g. `new() { size = 20 }`) inherits the value the UIRect's shadow at that index already
has, so you only specify what changes. A brand-new shadow index falls back to the built-in defaults.

To remove every shadow, assign `Shadows = UIRectStyle.NoShadows` (like CSS `box-shadow: none`);
leaving `Shadows` unset leaves the existing shadows untouched.

### Animation with Callback

```csharp
uiRect.AnimateTo(targetStyle, 0.5f, null, () =>
{
    Debug.Log("Animation complete!");
});
```

### Creating a Button Hover Effect

```csharp
public class UIRectButton : MonoBehaviour
{
    public UIRectImage uiRect;

    private UIRectStyle normalStyle;
    private UIRectStyle hoverStyle;

    void Start()
    {
        normalStyle = new UIRectStyle
        {
            FillColor = Color.white,
            BorderWidth = 2,
            BorderColor = Color.gray,
            Radius = new Vector4(10, 10, 10, 10),
            Shadows = new()
            {
                new()
                {
                    color = new(0, 0, 0, 0.3f),
                    size = 5,
                    offset = new(0, -2, 0)
                }
            }
        };

        hoverStyle = new UIRectStyle
        {
            FillColor = new Color(0.9f, 0.9f, 1f),
            BorderColor = Color.blue,
            // Only grow the shadow; color and offset are left unset, so they inherit
            // whatever the shadow currently has (here, normalStyle's values).
            Shadows = new() { new() { size = 15 } }
        };

        uiRect.Style = normalStyle;
    }

    void OnPointerEnter()
    {
        uiRect.AnimateTo(hoverStyle, 0.2f);
    }

    void OnPointerExit()
    {
        uiRect.AnimateTo(normalStyle, 0.2f);
    }
}
```

## Bevels

Bevels shade the edge of the rect to give it a raised, three-dimensional look, with a specular highlight and
parallax mapping that responds to the viewing angle.

![Nested beveled rounded rectangles](Docs~/bevels.gif)


## Masking

Add a `UIRectMask` component to clip child UI with a rounded, antialiased mask. Unlike the built-in `RectMask2D`, it
stays correct when the mask is rotated or scaled.

```csharp
// Add to a GameObject to clip its children to rounded corners
UIRectMask mask = gameObject.AddComponent<UIRectMask>();
mask.radius = new Vector4(20, 20, 20, 20);
```

Clips other **UIRect** graphics out of the box. To clip **TextMeshPro** text, import the **TextMeshPro Masking**
sample (Package Manager > UIRect > Samples); requires TextMeshPro with Essentials imported.

## Performance Notes

- All rendering is GPU-accelerated via custom shader
- Animations tick from `Canvas.preWillRenderCanvases` rather than per-component `Update()` calls
- Animations use unscaled time, so they keep running while the game is paused (`Time.timeScale = 0`)
- Minimal CPU overhead during animations
- Shares materials between instances to support batching

## Compatibility

- Unity 2021.3 or later

## Credits

Created by [Jon Shamir](https://jonshamir.com)

Shadow effects based on [Fast Rounded Rectangle Shadows by Evan Wallace](https://madebyevan.com/shaders/fast-rounded-rectangle-shadows/), released under [CC0](https://creativecommons.org/publicdomain/zero/1.0/)

### Was this made with AI?

I've been using the core of this library on projects ever since 2021, before the AI coding era. However, AI enabled me
to package it up nicely and release it, adding features, documentation, etc.

Feel free to open issues or PRs.