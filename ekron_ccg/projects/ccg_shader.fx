//=============================================================================
// card_shader.fx - Optimized DirectX 10 shader for 256MB VRAM systems
// 
// Features:
// - Single pass rendering for performance
// - Optional glow effect for selected cards
// - Texture compression support (BC1/DXT1)
// - Minimal memory footprint
//=============================================================================

//-----------------------------------------------------------------------------
// Global Variables
//-----------------------------------------------------------------------------
matrix worldMatrix;
matrix viewMatrix;
matrix projectionMatrix;
float glowIntensity = 0.0f;

//-----------------------------------------------------------------------------
// Texture and Sampler
//-----------------------------------------------------------------------------
Texture2D cardTexture;

SamplerState SampleType
{
    Filter = MIN_MAG_MIP_LINEAR;
    AddressU = Clamp;
    AddressV = Clamp;
    MaxAnisotropy = 1; // Low anisotropy for memory savings
};

//-----------------------------------------------------------------------------
// Structures
//-----------------------------------------------------------------------------
struct VertexInputType
{
    float4 position : POSITION;
    float2 tex : TEXCOORD0;
};

struct PixelInputType
{
    float4 position : SV_POSITION;
    float2 tex : TEXCOORD0;
};

//-----------------------------------------------------------------------------
// Vertex Shader
//-----------------------------------------------------------------------------
PixelInputType CardVertexShader(VertexInputType input)
{
    PixelInputType output;
    
    // Change position to 4 components for proper matrix multiplication
    input.position.w = 1.0f;
    
    // Calculate vertex position
    output.position = mul(input.position, worldMatrix);
    output.position = mul(output.position, viewMatrix);
    output.position = mul(output.position, projectionMatrix);
    
    // Pass texture coordinates to pixel shader
    output.tex = input.tex;
    
    return output;
}

//-----------------------------------------------------------------------------
// Pixel Shader
//-----------------------------------------------------------------------------
float4 CardPixelShader(PixelInputType input) : SV_Target
{
    float4 textureColor;
    float4 glowColor;
    
    // Sample texture
    textureColor = cardTexture.Sample(SampleType, input.tex);
    
    // Apply glow effect if intensity > 0
    if (glowIntensity > 0.0f)
    {
        glowColor = float4(1.0f, 0.8f, 0.2f, 1.0f); // Golden glow
        textureColor.rgb = lerp(textureColor.rgb, glowColor.rgb, glowIntensity * 0.3f);
    }
    
    return textureColor;
}

//-----------------------------------------------------------------------------
// Main Technique - Optimized for low VRAM
//-----------------------------------------------------------------------------
technique10 CardTechnique
{
    pass P0
    {
        SetVertexShader(CompileShader(vs_4_0, CardVertexShader()));
        SetPixelShader(CompileShader(ps_4_0, CardPixelShader()));
        SetGeometryShader(NULL);
    }
}

//-----------------------------------------------------------------------------
// Grayscale Technique for Disabled Cards
//-----------------------------------------------------------------------------
float4 CardGrayscalePixelShader(PixelInputType input) : SV_Target
{
    float4 textureColor = cardTexture.Sample(SampleType, input.tex);
    
    // Convert to grayscale using luminance weights
    float gray = dot(textureColor.rgb, float3(0.299f, 0.587f, 0.114f));
    textureColor.rgb = float3(gray, gray, gray);
    
    // Slightly darken disabled cards
    textureColor.rgb *= 0.7f;
    
    return textureColor;
}

technique10 CardGrayscaleTechnique
{
    pass P0
    {
        SetVertexShader(CompileShader(vs_4_0, CardVertexShader()));
        SetPixelShader(CompileShader(ps_4_0, CardGrayscalePixelShader()));
        SetGeometryShader(NULL);
    }
}

//-----------------------------------------------------------------------------
// Simple Border Highlight Technique
//-----------------------------------------------------------------------------
float4 CardBorderPixelShader(PixelInputType input) : SV_Target
{
    float4 textureColor = cardTexture.Sample(SampleType, input.tex);
    float2 uv = input.tex;
    
    // Calculate distance from edges
    float2 edgeDist = min(uv, 1.0f - uv);
    float minDist = min(edgeDist.x, edgeDist.y);
    
    // Create border effect
    float borderWidth = 0.05f;
    if (minDist < borderWidth && glowIntensity > 0.0f)
    {
        float3 borderColor = float3(1.0f, 0.8f, 0.2f);
        float borderStrength = smoothstep(0.0f, borderWidth, minDist);
        textureColor.rgb = lerp(borderColor, textureColor.rgb, borderStrength);
    }
    
    return textureColor;
}

technique10 CardBorderTechnique
{
    pass P0
    {
        SetVertexShader(CompileShader(vs_4_0, CardVertexShader()));
        SetPixelShader(CompileShader(ps_4_0, CardBorderPixelShader()));
        SetGeometryShader(NULL);
    }
}
