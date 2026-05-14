{*******************************************************************************
  Ekron CCG - DirectX 10 Renderer Unit for Free Pascal

  Optimized for 256MB VRAM systems
  Features:
  - Memory-efficient texture management
  - Dynamic resource pooling
  - Automatic texture compression
  - LOD (Level of Detail) support for cards

  Author: Rings CE Team
  License: GPL-3.0
*******************************************************************************}

unit DX10Renderer;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}

interface

uses
  Windows, SysUtils, Classes, Math, D3D10, DXGI, D3DX10;

const
  MAX_TEXTURE_SIZE = 512;           // Maximum texture dimension
  MAX_CARD_TEXTURES = 100;          // Limit card textures loaded
  VRAM_BUDGET = 256 * 1024 * 1024;  // 256MB VRAM budget
  CARD_WIDTH = 256;                 // Card texture width
  CARD_HEIGHT = 384;                // Card texture height (2:3 ratio)

type
  { Forward declarations }
  TDX10Renderer = class;
  TCardTexture = class;
  TTextureManager = class;

  { Vertex structure for card rendering }
  TCardVertex = record
    Position: TD3DXVector3;
    TexCoord: TD3DXVector2;
  end;

  { Texture quality levels for LOD }
  TTextureQuality = (tqLow, tqMedium, tqHigh);

  { Card texture class with memory management }
  TCardTexture = class
  private
    FTexture: ID3D10ShaderResourceView;
    FDevice: ID3D10Device;
    FFilename: string;
    FMemoryUsed: Cardinal;
    FLastUsedTime: TDateTime;
    FQuality: TTextureQuality;
    FIsLoaded: Boolean;
  public
    constructor Create(ADevice: ID3D10Device; const AFilename: string;
                      AQuality: TTextureQuality = tqMedium);
    destructor Destroy; override;

    function Load: Boolean;
    procedure Unload;
    function GetTexture: ID3D10ShaderResourceView;

    property Filename: string read FFilename;
    property MemoryUsed: Cardinal read FMemoryUsed;
    property LastUsedTime: TDateTime read FLastUsedTime write FLastUsedTime;
    property IsLoaded: Boolean read FIsLoaded;
    property Quality: TTextureQuality read FQuality;
  end;

  { Texture manager with VRAM budget management }
  TTextureManager = class
  private
    FDevice: ID3D10Device;
    FTextures: TList;
    FCurrentMemoryUsage: Cardinal;
    FMaxMemoryUsage: Cardinal;

    procedure EvictLRUTextures(ARequiredMemory: Cardinal);
  public
    constructor Create(ADevice: ID3D10Device; AMaxMemory: Cardinal);
    destructor Destroy; override;

    function LoadTexture(const AFilename: string;
                        AQuality: TTextureQuality = tqMedium): TCardTexture;
    procedure ReleaseTexture(ATexture: TCardTexture);
    procedure OptimizeMemory;

    property CurrentMemoryUsage: Cardinal read FCurrentMemoryUsage;
    property MaxMemoryUsage: Cardinal read FMaxMemoryUsage;
  end;

  { Card shader class }
  TCardShader = class
  private
    FEffect: ID3D10Effect;
    FTechnique: ID3D10EffectTechnique;
    FInputLayout: ID3D10InputLayout;
    FDevice: ID3D10Device;

    FWorldMatrixPtr: ID3D10EffectMatrixVariable;
    FViewMatrixPtr: ID3D10EffectMatrixVariable;
    FProjectionMatrixPtr: ID3D10EffectMatrixVariable;
    FTexturePtr: ID3D10EffectShaderResourceVariable;
    FGlowIntensityPtr: ID3D10EffectScalarVariable;

  public
    constructor Create(ADevice: ID3D10Device);
    destructor Destroy; override;

    function Initialize(const AShaderFile: string): Boolean;
    procedure Shutdown;

    function Render(AIndexCount: Integer;
                   const AWorld, AView, AProjection: TD3DXMatrix;
                   ATexture: ID3D10ShaderResourceView;
                   AGlowIntensity: Single = 0.0): Boolean;
  end;

  { Card model class }
  TCardModel = class
  private
    FDevice: ID3D10Device;
    FVertexBuffer: ID3D10Buffer;
    FIndexBuffer: ID3D10Buffer;
    FVertexCount: Integer;
    FIndexCount: Integer;

  public
    constructor Create(ADevice: ID3D10Device);
    destructor Destroy; override;

    function Initialize: Boolean;
    procedure Shutdown;
    procedure Render;
  end;

  { Main DirectX 10 Renderer }
  TDX10Renderer = class
  private
    FDevice: ID3D10Device;
    FSwapChain: IDXGISwapChain;
    FRenderTargetView: ID3D10RenderTargetView;
    FDepthStencilBuffer: ID3D10Texture2D;
    FDepthStencilState: ID3D10DepthStencilState;
    FDepthStencilView: ID3D10DepthStencilView;
    FRasterState: ID3D10RasterizerState;
    FAlphaBlendState: ID3D10BlendState;
    FNoBlendState: ID3D10BlendState;

    FTextureManager: TTextureManager;
    FCardShader: TCardShader;

    FProjectionMatrix: TD3DXMatrix;
    FWorldMatrix: TD3DXMatrix;
    FOrthoMatrix: TD3DXMatrix;

    FVSyncEnabled: Boolean;
    FScreenWidth: Integer;
    FScreenHeight: Integer;

  public
    constructor Create;
    destructor Destroy; override;

    function Initialize(AHwnd: HWND; AWidth, AHeight: Integer;
                       AVSync, AFullscreen: Boolean): Boolean;
    procedure Shutdown;

    procedure BeginScene(R, G, B, A: Single);
    procedure EndScene;

    procedure SetBlendState(AEnable: Boolean);
    procedure SetDepthStencilState(AEnable: Boolean);

    function LoadCardTexture(const AFilename: string): TCardTexture;
    procedure RenderCard(X, Y, Width, Height: Single; ATexture: TCardTexture;
                        AGlowIntensity: Single = 0.0);

    property Device: ID3D10Device read FDevice;
    property TextureManager: TTextureManager read FTextureManager;
    property ProjectionMatrix: TD3DXMatrix read FProjectionMatrix;
    property WorldMatrix: TD3DXMatrix read FWorldMatrix;
    property OrthoMatrix: TD3DXMatrix read FOrthoMatrix;
  end;

implementation

{ TCardTexture }

constructor TCardTexture.Create(ADevice: ID3D10Device; const AFilename: string;
  AQuality: TTextureQuality);
begin
  inherited Create;
  FDevice := ADevice;
  FFilename := AFilename;
  FQuality := AQuality;
  FTexture := nil;
  FMemoryUsed := 0;
  FIsLoaded := False;
  FLastUsedTime := Now;
end;

destructor TCardTexture.Destroy;
begin
  Unload;
  inherited;
end;

function TCardTexture.Load: Boolean;
var
  LoadInfo: TD3DX10_IMAGE_LOAD_INFO;
  MaxSize: Integer;
begin
  Result := False;
  if FIsLoaded then Exit(True);

  // Calculate texture size based on quality
  case FQuality of
    tqLow: MaxSize := 128;
    tqMedium: MaxSize := 256;
    tqHigh: MaxSize := 512;
  else
    MaxSize := 256;
  end;

  // Setup load info for memory optimization
  FillChar(LoadInfo, SizeOf(LoadInfo), 0);
  LoadInfo.Width := MaxSize;
  LoadInfo.Height := MaxSize * 3 div 2; // 2:3 aspect ratio
  LoadInfo.Depth := D3DX10_DEFAULT;
  LoadInfo.FirstMipLevel := D3DX10_DEFAULT;
  LoadInfo.MipLevels := 1; // No mipmaps to save memory
  LoadInfo.Usage := D3D10_USAGE_DEFAULT;
  LoadInfo.BindFlags := D3D10_BIND_SHADER_RESOURCE;
  LoadInfo.CpuAccessFlags := 0;
  LoadInfo.MiscFlags := 0;
  LoadInfo.Format := DXGI_FORMAT_BC1_UNORM; // DXT1 compression
  LoadInfo.Filter := D3DX10_FILTER_TRIANGLE;
  LoadInfo.MipFilter := D3DX10_FILTER_LINEAR;
  LoadInfo.pSrcInfo := nil;

  // Load texture with compression
  if SUCCEEDED(D3DX10CreateShaderResourceViewFromFileA(
    FDevice, PAnsiChar(AnsiString(FFilename)), @LoadInfo, nil,
    @FTexture, nil)) then
  begin
    // Calculate approximate memory usage
    // BC1 (DXT1) uses 0.5 bytes per pixel
    FMemoryUsed := (LoadInfo.Width * LoadInfo.Height) div 2;
    FIsLoaded := True;
    FLastUsedTime := Now;
    Result := True;
  end;
end;

procedure TCardTexture.Unload;
begin
  if Assigned(FTexture) then
  begin
    FTexture := nil;
    FIsLoaded := False;
    FMemoryUsed := 0;
  end;
end;

function TCardTexture.GetTexture: ID3D10ShaderResourceView;
begin
  if not FIsLoaded then
    Load;
  FLastUsedTime := Now;
  Result := FTexture;
end;

{ TTextureManager }

constructor TTextureManager.Create(ADevice: ID3D10Device; AMaxMemory: Cardinal);
begin
  inherited Create;
  FDevice := ADevice;
  FTextures := TList.Create;
  FMaxMemoryUsage := AMaxMemory;
  FCurrentMemoryUsage := 0;
end;

destructor TTextureManager.Destroy;
var
  I: Integer;
begin
  for I := FTextures.Count - 1 downto 0 do
    TCardTexture(FTextures[I]).Free;
  FTextures.Free;
  inherited;
end;

procedure TTextureManager.EvictLRUTextures(ARequiredMemory: Cardinal);
var
  I, OldestIndex: Integer;
  OldestTime: TDateTime;
  Texture: TCardTexture;
begin
  // Evict least recently used textures until we have enough memory
  while (FCurrentMemoryUsage + ARequiredMemory > FMaxMemoryUsage) and
        (FTextures.Count > 0) do
  begin
    OldestIndex := -1;
    OldestTime := Now;

    // Find oldest texture
    for I := 0 to FTextures.Count - 1 do
    begin
      Texture := TCardTexture(FTextures[I]);
      if Texture.IsLoaded and (Texture.LastUsedTime < OldestTime) then
      begin
        OldestTime := Texture.LastUsedTime;
        OldestIndex := I;
      end;
    end;

    if OldestIndex >= 0 then
    begin
      Texture := TCardTexture(FTextures[OldestIndex]);
      Dec(FCurrentMemoryUsage, Texture.MemoryUsed);
      Texture.Unload;
    end
    else
      Break; // No more textures to unload
  end;
end;

function TTextureManager.LoadTexture(const AFilename: string;
  AQuality: TTextureQuality): TCardTexture;
var
  I: Integer;
  Texture: TCardTexture;
  EstimatedSize: Cardinal;
begin
  // Check if texture already exists
  for I := 0 to FTextures.Count - 1 do
  begin
    Texture := TCardTexture(FTextures[I]);
    if Texture.Filename = AFilename then
      Exit(Texture);
  end;

  // Create new texture
  Texture := TCardTexture.Create(FDevice, AFilename, AQuality);

  // Estimate memory requirement
  case AQuality of
    tqLow: EstimatedSize := (128 * 192) div 2;    // 12KB
    tqMedium: EstimatedSize := (256 * 384) div 2; // 48KB
    tqHigh: EstimatedSize := (512 * 768) div 2;   // 192KB
  else
    EstimatedSize := (256 * 384) div 2;
  end;

  // Ensure we have enough memory
  EvictLRUTextures(EstimatedSize);

  // Load texture
  if Texture.Load then
  begin
    Inc(FCurrentMemoryUsage, Texture.MemoryUsed);
    FTextures.Add(Texture);
    Result := Texture;
  end
  else
  begin
    Texture.Free;
    Result := nil;
  end;
end;

procedure TTextureManager.ReleaseTexture(ATexture: TCardTexture);
var
  Index: Integer;
begin
  Index := FTextures.IndexOf(ATexture);
  if Index >= 0 then
  begin
    if ATexture.IsLoaded then
      Dec(FCurrentMemoryUsage, ATexture.MemoryUsed);
    FTextures.Delete(Index);
    ATexture.Free;
  end;
end;

procedure TTextureManager.OptimizeMemory;
var
  I: Integer;
  Texture: TCardTexture;
  CutoffTime: TDateTime;
begin
  // Unload textures not used in the last minute
  CutoffTime := Now - (1 / 1440); // 1 minute ago

  for I := FTextures.Count - 1 downto 0 do
  begin
    Texture := TCardTexture(FTextures[I]);
    if Texture.IsLoaded and (Texture.LastUsedTime < CutoffTime) then
    begin
      Dec(FCurrentMemoryUsage, Texture.MemoryUsed);
      Texture.Unload;
    end;
  end;
end;

{ TCardShader }

constructor TCardShader.Create(ADevice: ID3D10Device);
begin
  inherited Create;
  FDevice := ADevice;
  FEffect := nil;
  FTechnique := nil;
  FInputLayout := nil;
end;

destructor TCardShader.Destroy;
begin
  Shutdown;
  inherited;
end;

function TCardShader.Initialize(const AShaderFile: string): Boolean;
var
  InputDesc: array[0..1] of TD3D10_INPUT_ELEMENT_DESC;
  PassDesc: TD3D10_PASS_DESC;
  Errors: ID3D10Blob;
begin
  Result := False;

  // Load shader effect
  if not SUCCEEDED(D3DX10CreateEffectFromFileA(
    PAnsiChar(AnsiString(AShaderFile)), nil, nil, 'fx_4_0',
    D3D10_SHADER_ENABLE_STRICTNESS, 0, FDevice, nil, nil,
    @FEffect, @Errors, nil)) then
  begin
    if Assigned(Errors) then
      OutputDebugStringA(PAnsiChar(Errors.GetBufferPointer));
    Exit;
  end;

  // Get technique
  FTechnique := FEffect.GetTechniqueByName('CardTechnique');
  if not Assigned(FTechnique) then Exit;

  // Setup input layout
  FillChar(InputDesc, SizeOf(InputDesc), 0);

  InputDesc[0].SemanticName := 'POSITION';
  InputDesc[0].SemanticIndex := 0;
  InputDesc[0].Format := DXGI_FORMAT_R32G32B32_FLOAT;
  InputDesc[0].InputSlot := 0;
  InputDesc[0].AlignedByteOffset := 0;
  InputDesc[0].InputSlotClass := D3D10_INPUT_PER_VERTEX_DATA;
  InputDesc[0].InstanceDataStepRate := 0;

  InputDesc[1].SemanticName := 'TEXCOORD';
  InputDesc[1].SemanticIndex := 0;
  InputDesc[1].Format := DXGI_FORMAT_R32G32_FLOAT;
  InputDesc[1].InputSlot := 0;
  InputDesc[1].AlignedByteOffset := 12;
  InputDesc[1].InputSlotClass := D3D10_INPUT_PER_VERTEX_DATA;
  InputDesc[1].InstanceDataStepRate := 0;

  // Create input layout
  FTechnique.GetPassByIndex(0).GetDesc(@PassDesc);
  if not SUCCEEDED(FDevice.CreateInputLayout(
    @InputDesc[0], 2, PassDesc.pIAInputSignature,
    PassDesc.IAInputSignatureSize, @FInputLayout)) then
    Exit;

  // Get shader variables
  FWorldMatrixPtr := FEffect.GetVariableByName('worldMatrix').AsMatrix;
  FViewMatrixPtr := FEffect.GetVariableByName('viewMatrix').AsMatrix;
  FProjectionMatrixPtr := FEffect.GetVariableByName('projectionMatrix').AsMatrix;
  FTexturePtr := FEffect.GetVariableByName('cardTexture').AsShaderResource;
  FGlowIntensityPtr := FEffect.GetVariableByName('glowIntensity').AsScalar;

  Result := True;
end;

procedure TCardShader.Shutdown;
begin
  if Assigned(FInputLayout) then
    FInputLayout := nil;
  if Assigned(FTechnique) then
    FTechnique := nil;
  if Assigned(FEffect) then
    FEffect := nil;
end;

function TCardShader.Render(AIndexCount: Integer;
  const AWorld, AView, AProjection: TD3DXMatrix;
  ATexture: ID3D10ShaderResourceView; AGlowIntensity: Single): Boolean;
var
  TechDesc: TD3D10_TECHNIQUE_DESC;
  I: Cardinal;
begin
  Result := False;

  // Set shader parameters
  FWorldMatrixPtr.SetMatrix(@AWorld);
  FViewMatrixPtr.SetMatrix(@AView);
  FProjectionMatrixPtr.SetMatrix(@AProjection);
  FTexturePtr.SetResource(ATexture);
  FGlowIntensityPtr.SetFloat(AGlowIntensity);

  // Set input layout
  FDevice.IASetInputLayout(FInputLayout);

  // Apply technique
  FTechnique.GetDesc(@TechDesc);
  for I := 0 to TechDesc.Passes - 1 do
  begin
    FTechnique.GetPassByIndex(I).Apply(0);
    FDevice.DrawIndexed(AIndexCount, 0, 0);
  end;

  Result := True;
end;

{ TCardModel }

constructor TCardModel.Create(ADevice: ID3D10Device);
begin
  inherited Create;
  FDevice := ADevice;
  FVertexBuffer := nil;
  FIndexBuffer := nil;
  FVertexCount := 4;
  FIndexCount := 6;
end;

destructor TCardModel.Destroy;
begin
  Shutdown;
  inherited;
end;

function TCardModel.Initialize: Boolean;
var
  Vertices: array[0..3] of TCardVertex;
  Indices: array[0..5] of Word;
  VertexBufferDesc, IndexBufferDesc: TD3D10_BUFFER_DESC;
  VertexData, IndexData: TD3D10_SUBRESOURCE_DATA;
begin
  Result := False;

  // Setup vertices (quad)
  Vertices[0].Position := D3DXVector3(-0.5, 0.75, 0.0);  // Top-left
  Vertices[0].TexCoord := D3DXVector2(0.0, 0.0);

  Vertices[1].Position := D3DXVector3(0.5, 0.75, 0.0);   // Top-right
  Vertices[1].TexCoord := D3DXVector2(1.0, 0.0);

  Vertices[2].Position := D3DXVector3(-0.5, -0.75, 0.0); // Bottom-left
  Vertices[2].TexCoord := D3DXVector2(0.0, 1.0);

  Vertices[3].Position := D3DXVector3(0.5, -0.75, 0.0);  // Bottom-right
  Vertices[3].TexCoord := D3DXVector2(1.0, 1.0);

  // Setup indices
  Indices[0] := 0; Indices[1] := 1; Indices[2] := 2;
  Indices[3] := 1; Indices[4] := 3; Indices[5] := 2;

  // Create vertex buffer
  FillChar(VertexBufferDesc, SizeOf(VertexBufferDesc), 0);
  VertexBufferDesc.Usage := D3D10_USAGE_DEFAULT;
  VertexBufferDesc.ByteWidth := SizeOf(TCardVertex) * FVertexCount;
  VertexBufferDesc.BindFlags := D3D10_BIND_VERTEX_BUFFER;

  FillChar(VertexData, SizeOf(VertexData), 0);
  VertexData.pSysMem := @Vertices[0];

  if not SUCCEEDED(FDevice.CreateBuffer(VertexBufferDesc, @VertexData,
    @FVertexBuffer)) then Exit;

  // Create index buffer
  FillChar(IndexBufferDesc, SizeOf(IndexBufferDesc), 0);
  IndexBufferDesc.Usage := D3D10_USAGE_DEFAULT;
  IndexBufferDesc.ByteWidth := SizeOf(Word) * FIndexCount;
  IndexBufferDesc.BindFlags := D3D10_BIND_INDEX_BUFFER;

  FillChar(IndexData, SizeOf(IndexData), 0);
  IndexData.pSysMem := @Indices[0];

  if not SUCCEEDED(FDevice.CreateBuffer(IndexBufferDesc, @IndexData,
    @FIndexBuffer)) then Exit;

  Result := True;
end;

procedure TCardModel.Shutdown;
begin
  if Assigned(FIndexBuffer) then
    FIndexBuffer := nil;
  if Assigned(FVertexBuffer) then
    FVertexBuffer := nil;
end;

procedure TCardModel.Render;
var
  Stride, Offset: UINT;
begin
  Stride := SizeOf(TCardVertex);
  Offset := 0;

  FDevice.IASetVertexBuffers(0, 1, @FVertexBuffer, @Stride, @Offset);
  FDevice.IASetIndexBuffer(FIndexBuffer, DXGI_FORMAT_R16_UINT, 0);
  FDevice.IASetPrimitiveTopology(D3D10_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
end;

{ TDX10Renderer }

constructor TDX10Renderer.Create;
begin
  inherited Create;
  FDevice := nil;
  FSwapChain := nil;
  FRenderTargetView := nil;
  FDepthStencilBuffer := nil;
  FDepthStencilState := nil;
  FDepthStencilView := nil;
  FRasterState := nil;
  FAlphaBlendState := nil;
  FNoBlendState := nil;
  FTextureManager := nil;
  FCardShader := nil;
  FVSyncEnabled := False;
end;

destructor TDX10Renderer.Destroy;
begin
  Shutdown;
  inherited;
end;

function TDX10Renderer.Initialize(AHwnd: HWND; AWidth, AHeight: Integer;
  AVSync, AFullscreen: Boolean): Boolean;
var
  SwapChainDesc: TDXGI_SWAP_CHAIN_DESC;
  BackBuffer: ID3D10Texture2D;
  DepthBufferDesc: TD3D10_TEXTURE2D_DESC;
  DepthStencilDesc: TD3D10_DEPTH_STENCIL_DESC;
  DepthStencilViewDesc: TD3D10_DEPTH_STENCIL_VIEW_DESC;
  RasterDesc: TD3D10_RASTERIZER_DESC;
  BlendDesc: TD3D10_BLEND_DESC;
  Viewport: TD3D10_VIEWPORT;
  FOV, Aspect: Single;
begin
  Result := False;

  FScreenWidth := AWidth;
  FScreenHeight := AHeight;
  FVSyncEnabled := AVSync;

  // Setup swap chain description
  FillChar(SwapChainDesc, SizeOf(SwapChainDesc), 0);
  SwapChainDesc.BufferCount := 1;
  SwapChainDesc.BufferDesc.Width := AWidth;
  SwapChainDesc.BufferDesc.Height := AHeight;
  SwapChainDesc.BufferDesc.Format := DXGI_FORMAT_R8G8B8A8_UNORM;
  if AVSync then
  begin
    SwapChainDesc.BufferDesc.RefreshRate.Numerator := 60;
    SwapChainDesc.BufferDesc.RefreshRate.Denominator := 1;
  end;
  SwapChainDesc.BufferUsage := DXGI_USAGE_RENDER_TARGET_OUTPUT;
  SwapChainDesc.OutputWindow := AHwnd;
  SwapChainDesc.SampleDesc.Count := 1;
  SwapChainDesc.SampleDesc.Quality := 0;
  SwapChainDesc.Windowed := not AFullscreen;

  // Create device and swap chain
  if not SUCCEEDED(D3D10CreateDeviceAndSwapChain(
    nil, D3D10_DRIVER_TYPE_HARDWARE, 0, 0, D3D10_SDK_VERSION,
    @SwapChainDesc, @FSwapChain, @FDevice)) then Exit;

  // Get back buffer and create render target view
  if not SUCCEEDED(FSwapChain.GetBuffer(0, ID3D10Texture2D, BackBuffer)) then Exit;
  if not SUCCEEDED(FDevice.CreateRenderTargetView(BackBuffer, nil,
    @FRenderTargetView)) then Exit;
  BackBuffer := nil;

  // Setup depth stencil buffer
  FillChar(DepthBufferDesc, SizeOf(DepthBufferDesc), 0);
  DepthBufferDesc.Width := AWidth;
  DepthBufferDesc.Height := AHeight;
  DepthBufferDesc.MipLevels := 1;
  DepthBufferDesc.ArraySize := 1;
  DepthBufferDesc.Format := DXGI_FORMAT_D24_UNORM_S8_UINT;
  DepthBufferDesc.SampleDesc.Count := 1;
  DepthBufferDesc.Usage := D3D10_USAGE_DEFAULT;
  DepthBufferDesc.BindFlags := D3D10_BIND_DEPTH_STENCIL;

  if not SUCCEEDED(FDevice.CreateTexture2D(DepthBufferDesc, nil,
    @FDepthStencilBuffer)) then Exit;

  // Create depth stencil state
  FillChar(DepthStencilDesc, SizeOf(DepthStencilDesc), 0);
  DepthStencilDesc.DepthEnable := True;
  DepthStencilDesc.DepthWriteMask := D3D10_DEPTH_WRITE_MASK_ALL;
  DepthStencilDesc.DepthFunc := D3D10_COMPARISON_LESS;

  if not SUCCEEDED(FDevice.CreateDepthStencilState(DepthStencilDesc,
    @FDepthStencilState)) then Exit;

  FDevice.OMSetDepthStencilState(FDepthStencilState, 1);

  // Create depth stencil view
  FillChar(DepthStencilViewDesc, SizeOf(DepthStencilViewDesc), 0);
  DepthStencilViewDesc.Format := DXGI_FORMAT_D24_UNORM_S8_UINT;
  DepthStencilViewDesc.ViewDimension := D3D10_DSV_DIMENSION_TEXTURE2D;

  if not SUCCEEDED(FDevice.CreateDepthStencilView(FDepthStencilBuffer,
    @DepthStencilViewDesc, @FDepthStencilView)) then Exit;

  // Bind render target
  FDevice.OMSetRenderTargets(1, @FRenderTargetView, FDepthStencilView);

  // Setup rasterizer state
  FillChar(RasterDesc, SizeOf(RasterDesc), 0);
  RasterDesc.AntialiasedLineEnable := False;
  RasterDesc.CullMode := D3D10_CULL_BACK;
  RasterDesc.DepthClipEnable := True;
  RasterDesc.FillMode := D3D10_FILL_SOLID;
  RasterDesc.FrontCounterClockwise := False;

  if not SUCCEEDED(FDevice.CreateRasterizerState(RasterDesc,
    @FRasterState)) then Exit;

  FDevice.RSSetState(FRasterState);

  // Setup viewport
  FillChar(Viewport, SizeOf(Viewport), 0);
  Viewport.Width := AWidth;
  Viewport.Height := AHeight;
  Viewport.MinDepth := 0.0;
  Viewport.MaxDepth := 1.0;
  FDevice.RSSetViewports(1, @Viewport);

  // Setup blend states
  FillChar(BlendDesc, SizeOf(BlendDesc), 0);
  BlendDesc.BlendEnable[0] := True;
  BlendDesc.SrcBlend := D3D10_BLEND_SRC_ALPHA;
  BlendDesc.DestBlend := D3D10_BLEND_INV_SRC_ALPHA;
  BlendDesc.BlendOp := D3D10_BLEND_OP_ADD;
  BlendDesc.SrcBlendAlpha := D3D10_BLEND_ONE;
  BlendDesc.DestBlendAlpha := D3D10_BLEND_ZERO;
  BlendDesc.BlendOpAlpha := D3D10_BLEND_OP_ADD;
  BlendDesc.RenderTargetWriteMask[0] := Byte(D3D10_COLOR_WRITE_ENABLE_ALL);

  if not SUCCEEDED(FDevice.CreateBlendState(BlendDesc, @FAlphaBlendState)) then Exit;

  BlendDesc.BlendEnable[0] := False;
  if not SUCCEEDED(FDevice.CreateBlendState(BlendDesc, @FNoBlendState)) then Exit;

  // Create projection matrix
  FOV := Pi / 4.0;
  Aspect := AWidth / AHeight;
  D3DXMatrixPerspectiveFovLH(@FProjectionMatrix, FOV, Aspect, 0.1, 1000.0);
  D3DXMatrixIdentity(@FWorldMatrix);
  D3DXMatrixOrthoLH(@FOrthoMatrix, AWidth, AHeight, 0.1, 1000.0);

  // Create texture manager with 256MB budget
  FTextureManager := TTextureManager.Create(FDevice, VRAM_BUDGET);

  // Create card shader
  FCardShader := TCardShader.Create(FDevice);
  if not FCardShader.Initialize('shaders\card_shader.fx') then Exit;

  Result := True;
end;

procedure TDX10Renderer.Shutdown;
begin
  if Assigned(FCardShader) then
    FreeAndNil(FCardShader);

  if Assigned(FTextureManager) then
    FreeAndNil(FTextureManager);

  if Assigned(FSwapChain) then
    FSwapChain.SetFullscreenState(False, nil);

  if Assigned(FAlphaBlendState) then
    FAlphaBlendState := nil;
  if Assigned(FNoBlendState) then
    FNoBlendState := nil;
  if Assigned(FRasterState) then
    FRasterState := nil;
  if Assigned(FDepthStencilView) then
    FDepthStencilView := nil;
  if Assigned(FDepthStencilState) then
    FDepthStencilState := nil;
  if Assigned(FDepthStencilBuffer) then
    FDepthStencilBuffer := nil;
  if Assigned(FRenderTargetView) then
    FRenderTargetView := nil;
  if Assigned(FSwapChain) then
    FSwapChain := nil;
  if Assigned(FDevice) then
    FDevice := nil;
end;

procedure TDX10Renderer.BeginScene(R, G, B, A: Single);
var
  Color: array[0..3] of Single;
begin
  Color[0] := R;
  Color[1] := G;
  Color[2] := B;
  Color[3] := A;

  FDevice.ClearRenderTargetView(FRenderTargetView, @Color[0]);
  FDevice.ClearDepthStencilView(FDepthStencilView,
    D3D10_CLEAR_DEPTH, 1.0, 0);
end;

procedure TDX10Renderer.EndScene;
begin
  if FVSyncEnabled then
    FSwapChain.Present(1, 0)
  else
    FSwapChain.Present(0, 0);
end;

procedure TDX10Renderer.SetBlendState(AEnable: Boolean);
var
  BlendFactor: array[0..3] of Single;
begin
  BlendFactor[0] := 0.0;
  BlendFactor[1] := 0.0;
  BlendFactor[2] := 0.0;
  BlendFactor[3] := 0.0;

  if AEnable then
    FDevice.OMSetBlendState(FAlphaBlendState, @BlendFactor[0], $FFFFFFFF)
  else
    FDevice.OMSetBlendState(FNoBlendState, @BlendFactor[0], $FFFFFFFF);
end;

procedure TDX10Renderer.SetDepthStencilState(AEnable: Boolean);
begin
  if AEnable then
    FDevice.OMSetDepthStencilState(FDepthStencilState, 1)
  else
    FDevice.OMSetDepthStencilState(nil, 1);
end;

function TDX10Renderer.LoadCardTexture(const AFilename: string): TCardTexture;
begin
  Result := FTextureManager.LoadTexture(AFilename, tqMedium);
end;

procedure TDX10Renderer.RenderCard(X, Y, Width, Height: Single;
  ATexture: TCardTexture; AGlowIntensity: Single);
var
  World, View, Projection: TD3DXMatrix;
  ScaleMatrix, TranslateMatrix: TD3DXMatrix;
  CardModel: TCardModel;
  CameraPos, CameraTarget, CameraUp: TD3DXVector3;
begin
  if not Assigned(ATexture) then Exit;

  // Setup world matrix
  D3DXMatrixScaling(@ScaleMatrix, Width, Height, 1.0);
  D3DXMatrixTranslation(@TranslateMatrix, X, Y, 0.0);
  D3DXMatrixMultiply(@World, @ScaleMatrix, @TranslateMatrix);

  // Setup view matrix
  CameraPos := D3DXVector3(0.0, 0.0, -10.0);
  CameraTarget := D3DXVector3(0.0, 0.0, 0.0);
  CameraUp := D3DXVector3(0.0, 1.0, 0.0);
  D3DXMatrixLookAtLH(@View, @CameraPos, @CameraTarget, @CameraUp);

  Projection := FProjectionMatrix;

  // Create and render card model
  CardModel := TCardModel.Create(FDevice);
  try
    if CardModel.Initialize then
    begin
      SetBlendState(True);
      CardModel.Render;
      FCardShader.Render(6, World, View, Projection,
        ATexture.GetTexture, AGlowIntensity);
      SetBlendState(False);
    end;
  finally
    CardModel.Free;
  end;
end;

end.
