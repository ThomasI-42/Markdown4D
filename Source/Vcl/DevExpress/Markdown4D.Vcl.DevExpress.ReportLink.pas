unit Markdown4D.Vcl.DevExpress.ReportLink;

interface

uses
  System.Classes,
  System.Types,
  Vcl.Graphics,
  cxDrawTextUtils,
  dxPSCore,
  dxPSGlbl,
  dxPrnPg,
  Markdown4D.Layout.Pagination,
  Markdown4D.Vcl.PrintDocument,
  Markdown4D.Vcl.Viewer;

type
  TdxMarkdownViewerReportLink = class;

  /// <summary>One printed page: the stretch of the document it shows and where on the page.</summary>
  TdxPSMarkdownPageRenderInfo = class(TdxPSPageRenderInfo)
  protected
    function GetPageSize: TPoint; override;

  public
    /// <summary>The printable part of the page that holds the document, in tenths of a millimetre.</summary>
    DetailsInTenthsOfMillimetre: TRect;
    Span: TMarkdownPageSpan;
    procedure AdjustDetailsRect;
    procedure Calculate; override;
    procedure CalculateBounds; override;
  end;

  /// <summary>Cuts the document into pages the way the printer page leaves room for it.</summary>
  TdxPSMarkdownReportLinkRenderInfo = class(TdxPSReportRenderInfo)
  private
    FPageSize: TPoint;
    function GetPageRenderInfo(const Index: Integer): TdxPSMarkdownPageRenderInfo;
    function GetReportLink: TdxMarkdownViewerReportLink;
    procedure Paginate(const Document: TMarkdownPrintDocument);
    function CreatePage(const Document: TMarkdownPrintDocument; const Top: Single): TdxPSMarkdownPageRenderInfo;
  protected
    procedure CalculatePageRenderInfos; override;
    procedure DoCalculate; override;
    function GetPageRenderInfoClass: TdxPSPageRenderInfoClass; override;
    function GetPageColCount: Integer; override;
    function GetPageRowCount: Integer; override;
    function GetPageSize: TPoint; override;
    function GetUnitsPerInch: Integer; override;
    function GetWindowScalePair: TdxWindowScalePair; override;
    function LoMetricValueToInternalUnits(Value: Integer): Integer; override;

  public
    property PageRenderInfos[const Index: Integer]: TdxPSMarkdownPageRenderInfo read GetPageRenderInfo;
    property ReportLink: TdxMarkdownViewerReportLink read GetReportLink;
  end;

  /// <summary>Draws a page as a metafile of its slice of the document, stretched onto the report canvas.</summary>
  TdxPSMarkdownReportRenderer = class(TdxPSReportRenderer)
  private
    FSavedPageSize: TPoint;
    FSavedTitleBounds: TRect;
    FSavedFootnotesBounds: TRect;
    FSavedTitleOffset: TPoint;
    FSavedFootnotesOffset: TPoint;
    FSavedPageHeaderBounds: TRect;
    FSavedPageFooterBounds: TRect;
    function GetPageRenderInfo: TdxPSMarkdownPageRenderInfo;
    function GetRenderInfo: TdxPSMarkdownReportLinkRenderInfo;
    function GetReportLink: TdxMarkdownViewerReportLink;
    procedure SaveBounds;
    procedure RestoreBounds;
    procedure ScaleBounds(const Numerator, Denominator: Integer);
  protected
    procedure PrepareFont(Font: TFont; AdjustOnScale: Boolean); override;
    procedure PrepareRenderPage; override;
    procedure RenderPageContent; override;
    procedure UnprepareRenderPage; override;

  public
    property PageRenderInfo: TdxPSMarkdownPageRenderInfo read GetPageRenderInfo;
    property RenderInfo: TdxPSMarkdownReportLinkRenderInfo read GetRenderInfo;
    property ReportLink: TdxMarkdownViewerReportLink read GetReportLink;
  end;

  /// <summary>
  /// Prints a <c>TMarkdownViewer</c> through the ExpressPrinting System: the document
  /// as the viewer shows it, cut into pages that never split a line of text, with the
  /// margins, headers, footers, title and footnotes of the component printer.
  /// </summary>
  TdxMarkdownViewerReportLink = class(TBasedxReportLink)
  private
    FDocument: TMarkdownPrintDocument;
    function GetViewer: TMarkdownViewer;
    function GetRenderInfo: TdxPSMarkdownReportLinkRenderInfo;
  protected
    procedure ConstructReport(ReportCells: TdxReportCells); override;
    procedure DoCustomDrawPageHeaderOrFooter(PageObject: TCustomdxPageObject; Canvas: TCanvas;
      PageIndex: Integer; Bounds: TRect; var DefaultDrawText, DefaultDrawBackground: Boolean); override;
    procedure DoCustomDrawPageTitle(Canvas: TCanvas; Bounds: TRect; var TextAlignX: TcxTextAlignX;
      var TextAlignY: TcxTextAlignY; var Color: TColor; Font: TFont; var Done: Boolean); override;
    function GetRealScaleFactor: Integer; override;
    function GetRendererClass: TdxPSReportRendererClass; override;
    function GetRenderInfoClass: TdxPSReportRenderInfoClass; override;
    procedure SetComponent(Value: TComponent); override;
    /// <summary>
    /// A new print document of the viewer, laid out afresh on every calculation so
    /// the report shows the text, theme and images the viewer has now. Nil without a viewer.
    /// </summary>
    function RenewDocument: TMarkdownPrintDocument;

  public
    destructor Destroy; override;
    class function Aggregable: Boolean; override;
    class function CanBeUsedAsStub: Boolean; override;
    class function Serializable: Boolean; override;
    function SupportsScaling: Boolean; override;
    property Document: TMarkdownPrintDocument read FDocument;
    property RenderInfo: TdxPSMarkdownReportLinkRenderInfo read GetRenderInfo;
    property Viewer: TMarkdownViewer read GetViewer;
  end;

implementation

uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Vcl.Forms,
  cxGeometry,
  dxPSUtl,
  dxPSReportRenderCanvas;

const
  TenthsOfMillimetrePerInch = 254;
  PercentScale = 100;

{ TdxPSMarkdownPageRenderInfo }

// The title and the footnotes of the report take room from the pages they
// show on, as does the offset of a page that is part of a composition.
procedure TdxPSMarkdownPageRenderInfo.AdjustDetailsRect;
begin
  const UnitsPerInch = RenderInfo.UnitsPerInch;

  CalculateCompositionPartInfo;
  if IsCompositionPagePart then
  begin
    Inc(DetailsInTenthsOfMillimetre.Top, MulDiv(PageOffset.Y, TenthsOfMillimetrePerInch, UnitsPerInch));
    Inc(DetailsInTenthsOfMillimetre.Left, MulDiv(PageOffset.X, TenthsOfMillimetrePerInch, UnitsPerInch));
  end;

  if HasTitle then
    Inc(DetailsInTenthsOfMillimetre.Top, MulDiv(TitleHeight, TenthsOfMillimetrePerInch, UnitsPerInch));

  if HasFootnotes then
    Dec(DetailsInTenthsOfMillimetre.Bottom, MulDiv(FootnotesHeight, TenthsOfMillimetrePerInch, UnitsPerInch));
end;

procedure TdxPSMarkdownPageRenderInfo.Calculate;
begin
  CalculateBounds;
  CalculateOffsets;
  CalculatePageHeaderAndFooterBounds;
end;

procedure TdxPSMarkdownPageRenderInfo.CalculateBounds;
begin
  DetailBounds := PrinterPage.PaintRectPixels;
end;

function TdxPSMarkdownPageRenderInfo.GetPageSize: TPoint;
begin
  Result := RenderInfo.PageSize;
end;

{ TdxPSMarkdownReportLinkRenderInfo }

procedure TdxPSMarkdownReportLinkRenderInfo.DoCalculate;
begin
  FPageSize := inherited GetPageSize;
  CalculateTitleBounds;
  CalculateFootnotesBounds;
  CalculateHeaderAndFooterBounds;
  CalculatePageRenderInfos;
end;

procedure TdxPSMarkdownReportLinkRenderInfo.CalculatePageRenderInfos;
begin
  VirtualPageCount := 0;

  const Document = ReportLink.RenewDocument;
  if Document = nil then
    Exit;

  Paginate(Document);

  for var Index := 0 to VirtualPageCount - 1 do
  begin
    PageRenderInfos[Index].Calculate;
  end;
end;

// Each page may leave a different height for the document, as only some
// carry the title or the footnotes, so the pages are cut one after another.
procedure TdxPSMarkdownReportLinkRenderInfo.Paginate(const Document: TMarkdownPrintDocument);
begin
  const PaintRect = PrinterPage.PaintRectLoMetric;
  Document.LayOut(PaintRect.Width, TenthsOfMillimetrePerInch);

  var Top: Single := 0;
  repeat
    const Page = CreatePage(Document, Top);
    Top := Page.Span.Bottom;
  until Top >= Document.ContentHeight;
end;

function TdxPSMarkdownReportLinkRenderInfo.CreatePage(const Document: TMarkdownPrintDocument;
  const Top: Single): TdxPSMarkdownPageRenderInfo;
begin
  Result := CreatePageRenderInfo(VirtualPageCount) as TdxPSMarkdownPageRenderInfo;
  Inc(VirtualPageCount);

  Result.DetailsInTenthsOfMillimetre := PrinterPage.PaintRectLoMetric;
  Result.AdjustDetailsRect;

  const AvailableHeight = Document.ToLayoutUnits(Max(1, Result.DetailsInTenthsOfMillimetre.Height), TenthsOfMillimetrePerInch);
  Result.Span := TMarkdownPageSpan.Create(Top, Document.NextPageBottom(Top, AvailableHeight));
end;

function TdxPSMarkdownReportLinkRenderInfo.GetPageRenderInfoClass: TdxPSPageRenderInfoClass;
begin
  Result := TdxPSMarkdownPageRenderInfo;
end;

function TdxPSMarkdownReportLinkRenderInfo.GetPageColCount: Integer;
begin
  Result := 1;
end;

function TdxPSMarkdownReportLinkRenderInfo.GetPageRowCount: Integer;
begin
  Result := VirtualPageCount;
end;

function TdxPSMarkdownReportLinkRenderInfo.GetPageSize: TPoint;
begin
  Result := FPageSize;
end;

function TdxPSMarkdownReportLinkRenderInfo.GetUnitsPerInch: Integer;
begin
  Result := Screen.PixelsPerInch;
end;

function TdxPSMarkdownReportLinkRenderInfo.GetWindowScalePair: TdxWindowScalePair;
begin
  Result.Numerator := PercentScale;
  Result.Denominator := PercentScale;
end;

// The document scales itself to the page, so the report scale factor plays
// no part here.
function TdxPSMarkdownReportLinkRenderInfo.LoMetricValueToInternalUnits(Value: Integer): Integer;
begin
  Result := MulDiv(Value, UnitsPerInch, TenthsOfMillimetrePerInch);
end;

function TdxPSMarkdownReportLinkRenderInfo.GetPageRenderInfo(const Index: Integer): TdxPSMarkdownPageRenderInfo;
begin
  Result := inherited PageRenderInfos[Index] as TdxPSMarkdownPageRenderInfo;
end;

function TdxPSMarkdownReportLinkRenderInfo.GetReportLink: TdxMarkdownViewerReportLink;
begin
  Result := inherited ReportLink as TdxMarkdownViewerReportLink;
end;

{ TdxPSMarkdownReportRenderer }

procedure TdxPSMarkdownReportRenderer.PrepareFont(Font: TFont; AdjustOnScale: Boolean);
begin
  if Canvas.IsPrinterCanvas then
    dxPSScaleFont(Font, Font.Size, PixelsPerInch)
  else
    inherited PrepareFont(Font, AdjustOnScale);
end;

procedure TdxPSMarkdownReportRenderer.PrepareRenderPage;
begin
  SaveBounds;
  ScaleBounds(PixelsPerInch, UnitsPerInch);
  inherited PrepareRenderPage;
end;

procedure TdxPSMarkdownReportRenderer.UnprepareRenderPage;
begin
  inherited UnprepareRenderPage;
  RestoreBounds;
end;

// The bounds go back as they were rather than scaled back, since rounding
// there and back at a resolution below that of the screen would move them a
// little with every page drawn.
procedure TdxPSMarkdownReportRenderer.SaveBounds;
begin
  FSavedPageSize := RenderInfo.FPageSize;
  FSavedTitleBounds := RenderInfo.TitleBounds;
  FSavedFootnotesBounds := RenderInfo.FootnotesBounds;
  FSavedTitleOffset := PageRenderInfo.TitleOffset;
  FSavedFootnotesOffset := PageRenderInfo.FootnotesOffset;
  FSavedPageHeaderBounds := PageRenderInfo.PageHeaderBounds;
  FSavedPageFooterBounds := PageRenderInfo.PageFooterBounds;
end;

procedure TdxPSMarkdownReportRenderer.RestoreBounds;
begin
  RenderInfo.FPageSize := FSavedPageSize;
  RenderInfo.TitleBounds := FSavedTitleBounds;
  RenderInfo.FootnotesBounds := FSavedFootnotesBounds;
  PageRenderInfo.TitleOffset := FSavedTitleOffset;
  PageRenderInfo.FootnotesOffset := FSavedFootnotesOffset;
  PageRenderInfo.PageHeaderBounds := FSavedPageHeaderBounds;
  PageRenderInfo.PageFooterBounds := FSavedPageFooterBounds;
end;

// The render info keeps its bounds in screen units; a page is drawn in the
// units of the device, so they are scaled there for the time of every page.
procedure TdxPSMarkdownReportRenderer.ScaleBounds(const Numerator, Denominator: Integer);
begin
  RenderInfo.FPageSize := ScalePoint(RenderInfo.FPageSize, Numerator, Denominator);
  RenderInfo.TitleBounds := cxRectScale(RenderInfo.TitleBounds, Numerator, Denominator);
  RenderInfo.FootnotesBounds := cxRectScale(RenderInfo.FootnotesBounds, Numerator, Denominator);
  PageRenderInfo.TitleOffset := ScalePoint(PageRenderInfo.TitleOffset, Numerator, Denominator);
  PageRenderInfo.FootnotesOffset := ScalePoint(PageRenderInfo.FootnotesOffset, Numerator, Denominator);
  PageRenderInfo.PageHeaderBounds := cxRectScale(PageRenderInfo.PageHeaderBounds, Numerator, Denominator);
  PageRenderInfo.PageFooterBounds := cxRectScale(PageRenderInfo.PageFooterBounds, Numerator, Denominator);
end;

// The slice of the document goes where the details of the page go, in the
// device units the renderer draws in.
procedure TdxPSMarkdownReportRenderer.RenderPageContent;
begin
  const Document = ReportLink.Document;
  if (Document = nil) or (ReportLink.Viewer = nil) then
    Exit;

  const Span = PageRenderInfo.Span;
  const Details = cxRectScale(PageRenderInfo.DetailsInTenthsOfMillimetre, PixelsPerInch, TenthsOfMillimetrePerInch);
  const Metafile = Document.CreateSliceMetafile(Span);
  try
    Canvas.DrawPicture(Metafile, Document.SliceTarget(Details, Span), ppmStretch, 1, 1);
  finally
    Metafile.Free;
  end;
end;

function TdxPSMarkdownReportRenderer.GetPageRenderInfo: TdxPSMarkdownPageRenderInfo;
begin
  Result := inherited PageRenderInfo as TdxPSMarkdownPageRenderInfo;
end;

function TdxPSMarkdownReportRenderer.GetRenderInfo: TdxPSMarkdownReportLinkRenderInfo;
begin
  Result := inherited RenderInfo as TdxPSMarkdownReportLinkRenderInfo;
end;

function TdxPSMarkdownReportRenderer.GetReportLink: TdxMarkdownViewerReportLink;
begin
  Result := inherited ReportLink as TdxMarkdownViewerReportLink;
end;

{ TdxMarkdownViewerReportLink }

destructor TdxMarkdownViewerReportLink.Destroy;
begin
  FreeAndNil(FDocument);

  inherited Destroy;
end;

class function TdxMarkdownViewerReportLink.Aggregable: Boolean;
begin
  Result := False;
end;

class function TdxMarkdownViewerReportLink.CanBeUsedAsStub: Boolean;
begin
  Result := False;
end;

class function TdxMarkdownViewerReportLink.Serializable: Boolean;
begin
  Result := False;
end;

function TdxMarkdownViewerReportLink.SupportsScaling: Boolean;
begin
  Result := False;
end;

function TdxMarkdownViewerReportLink.RenewDocument: TMarkdownPrintDocument;
begin
  FreeAndNil(FDocument);

  if Viewer <> nil then
    FDocument := Viewer.CreatePrintDocument;

  Result := FDocument;
end;

// The document asks the viewer for its images, so it may not outlive the
// viewer it came from, as it would when the viewer is freed under the link.
procedure TdxMarkdownViewerReportLink.SetComponent(Value: TComponent);
begin
  if Value <> Component then
    FreeAndNil(FDocument);

  inherited SetComponent(Value);
end;

procedure TdxMarkdownViewerReportLink.ConstructReport(ReportCells: TdxReportCells);
begin
  // The pages are drawn straight from the document; there are no report cells.
end;

procedure TdxMarkdownViewerReportLink.DoCustomDrawPageHeaderOrFooter(PageObject: TCustomdxPageObject;
  Canvas: TCanvas; PageIndex: Integer; Bounds: TRect; var DefaultDrawText, DefaultDrawBackground: Boolean);
begin
  // Headers and footers are drawn in device units here, so the event gets the
  // resolution of the renderer rather than that of the report.
  var PixelsNumerator := Renderer.PixelsPerInch;
  DoParentCustomDrawPageHeaderOrFooter(PageObject, Canvas, PageIndex, Bounds, DefaultDrawText, DefaultDrawBackground,
    PixelsNumerator);

  if not (DefaultDrawText or DefaultDrawBackground) then
    Exit;

  if PageObject is TdxPageHeader then
  begin
    if Assigned(OnCustomDrawPageHeader) then
      OnCustomDrawPageHeader(Self, Canvas, PageIndex, Bounds, PixelsNumerator, PixelsDenominator, DefaultDrawText,
        DefaultDrawBackground);
  end
  else
  begin
    if Assigned(OnCustomDrawPageFooter) then
      OnCustomDrawPageFooter(Self, Canvas, PageIndex, Bounds, PixelsNumerator, PixelsDenominator, DefaultDrawText,
        DefaultDrawBackground);
  end;
end;

procedure TdxMarkdownViewerReportLink.DoCustomDrawPageTitle(Canvas: TCanvas; Bounds: TRect;
  var TextAlignX: TcxTextAlignX; var TextAlignY: TcxTextAlignY; var Color: TColor; Font: TFont;
  var Done: Boolean);
begin
  var PixelsNumerator := Renderer.PixelsPerInch;
  DoParentCustomDrawReportTitle(Canvas, Bounds, TextAlignX, TextAlignY, Color, Font, Done, PixelsNumerator);

  if not Done and Assigned(OnCustomDrawReportLinkTitle) then
    OnCustomDrawReportLinkTitle(Self, Canvas, Bounds, PixelsNumerator, PixelsDenominator, TextAlignX, TextAlignY,
      Color, Font, Done);
end;

function TdxMarkdownViewerReportLink.GetRealScaleFactor: Integer;
begin
  Result := PercentScale;
end;

function TdxMarkdownViewerReportLink.GetRendererClass: TdxPSReportRendererClass;
begin
  Result := TdxPSMarkdownReportRenderer;
end;

function TdxMarkdownViewerReportLink.GetRenderInfoClass: TdxPSReportRenderInfoClass;
begin
  Result := TdxPSMarkdownReportLinkRenderInfo;
end;

function TdxMarkdownViewerReportLink.GetRenderInfo: TdxPSMarkdownReportLinkRenderInfo;
begin
  Result := inherited RenderInfo as TdxPSMarkdownReportLinkRenderInfo;
end;

function TdxMarkdownViewerReportLink.GetViewer: TMarkdownViewer;
begin
  Result := Component as TMarkdownViewer;
end;

// The component printer finds the link for a viewer through this
// registration, so it has to be in place as soon as the unit is part of a
// program; a class constructor runs only when the linker keeps it.
initialization
  dxPSRegisterReportLink(TdxMarkdownViewerReportLink, TMarkdownViewer, nil);

finalization
  dxPSUnregisterReportLink(TdxMarkdownViewerReportLink, TMarkdownViewer, nil);

end.
