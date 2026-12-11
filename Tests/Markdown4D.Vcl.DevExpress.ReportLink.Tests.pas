unit Markdown4D.Vcl.DevExpress.ReportLink.Tests;

interface

uses
  DUnitX.TestFramework,
  Vcl.Graphics,
  dxPSCore,
  dxPSReportRenderCanvas,
  Markdown4D.Vcl.DevExpress.ReportLink,
  Markdown4D.Vcl.Viewer;

type
  /// <summary>A render canvas that claims a resolution of its own, as a printer would.</summary>
  TFixedResolutionRenderCanvas = class(TdxPSReportRenderCanvas)
  private
    FPixelsPerInch: Integer;
  protected
    function GetPixelsPerInch: Integer; override;

  public
    constructor Create(const Canvas: TCanvas; const PixelsPerInch: Integer);
  end;

  [TestFixture]
  TMarkdownDevExpressReportLinkTests = class
  private
    const
      TenthsOfMillimetrePerInch = 254;
      ParagraphCount = 200;
      A4WidthInTenthsOfMillimetre = 2100;
      A4HeightInTenthsOfMillimetre = 2970;
      // Below the resolution of any screen, which the report keeps its bounds
      // in, so bounds scaled down to it and back up again come out different.
      LowPixelsPerInch = 71;
      RenderCount = 3;
      BitmapSize = 200;
      ShortMarkdown = '# Title'#10#10'One paragraph.';
      OtherMarkdown = 'Another viewer.';
    var
      FComponentPrinter: TdxComponentPrinter;
      FViewer: TMarkdownViewer;
    class function Paragraphs(const Count: Integer): string;
    function AddLink: TdxMarkdownViewerReportLink;

  public
    [Setup]
    procedure Setup;

    [TearDown]
    procedure TearDown;

    [Test]
    procedure Registration_Viewer_FindsMarkdownReportLink;

    [Test]
    procedure AddLink_Viewer_CreatesMarkdownReportLink;

    [Test]
    procedure PageCount_ShortDocument_IsOne;

    [Test]
    procedure PageCount_LongDocument_MatchesPagesOfPrintDocument;

    [Test]
    procedure Pages_LongDocument_FollowOneAnotherToTheEnd;

    [Test]
    procedure Pages_TitleOnFirstPage_ShortensOnlyFirstPage;

    [Test]
    procedure Component_ViewerFreed_DropsDocument;

    [Test]
    procedure Component_OtherViewer_PrintsOtherViewer;

    [Test]
    procedure RenderPage_SeveralTimesAtLowResolution_KeepsBounds;
  end;

implementation

uses
  System.SysUtils,
  System.Types,
  Winapi.Windows,
  dxPrnDev,
  Markdown4D.Vcl.PrintDocument;

{ TFixedResolutionRenderCanvas }

constructor TFixedResolutionRenderCanvas.Create(const Canvas: TCanvas; const PixelsPerInch: Integer);
begin
  inherited Create(Canvas);

  FPixelsPerInch := PixelsPerInch;
end;

function TFixedResolutionRenderCanvas.GetPixelsPerInch: Integer;
begin
  Result := FPixelsPerInch;
end;

{ TMarkdownDevExpressReportLinkTests }

class function TMarkdownDevExpressReportLinkTests.Paragraphs(const Count: Integer): string;
begin
  Result := '';

  for var Index := 1 to Count do
  begin
    Result := Result + Format('Paragraph number %d with a few words in it.'#10#10, [Index]);
  end;
end;

function TMarkdownDevExpressReportLinkTests.AddLink: TdxMarkdownViewerReportLink;
begin
  Result := FComponentPrinter.AddLink(FViewer) as TdxMarkdownViewerReportLink;
  Result.PrinterPage.DMPaper := DMPAPER_A4;
  Result.PrinterPage.Orientation := poPortrait;
end;

procedure TMarkdownDevExpressReportLinkTests.Setup;
begin
  FComponentPrinter := TdxComponentPrinter.Create(nil);
  FViewer := TMarkdownViewer.Create(nil);
end;

procedure TMarkdownDevExpressReportLinkTests.TearDown;
begin
  FreeAndNil(FComponentPrinter);
  FreeAndNil(FViewer);
end;

procedure TMarkdownDevExpressReportLinkTests.Registration_Viewer_FindsMarkdownReportLink;
begin
  Assert.IsTrue(dxPSLinkClassByCompClass(TMarkdownViewer) = TdxMarkdownViewerReportLink,
    'The component printer knows the link for a viewer');
end;

procedure TMarkdownDevExpressReportLinkTests.AddLink_Viewer_CreatesMarkdownReportLink;
begin
  const Link = FComponentPrinter.AddLink(FViewer);

  Assert.IsTrue(Link is TdxMarkdownViewerReportLink, Link.ClassName);
  Assert.IsTrue(TdxMarkdownViewerReportLink(Link).Viewer = FViewer, 'The link prints the viewer it was added for');
end;

procedure TMarkdownDevExpressReportLinkTests.PageCount_ShortDocument_IsOne;
begin
  FViewer.Text := ShortMarkdown;
  const Link = AddLink;

  Link.RebuildReport;

  Assert.AreEqual(1, Link.PageCount);
end;

// Without a title or footnotes every page leaves the document the same
// height, so the link cuts it as the print document does on its own.
procedure TMarkdownDevExpressReportLinkTests.PageCount_LongDocument_MatchesPagesOfPrintDocument;
begin
  FViewer.Text := Paragraphs(ParagraphCount);
  const Link = AddLink;
  Link.ReportTitle.Mode := tmNone;
  Link.ReportFootnotes.Mode := fnmNone;

  Link.RebuildReport;

  const PageSize = Link.PrinterPage.PageSizeLoMetric;
  Assert.AreEqual(A4WidthInTenthsOfMillimetre, PageSize.X, 'A4 width');
  Assert.AreEqual(A4HeightInTenthsOfMillimetre, PageSize.Y, 'A4 height');

  const PaintRect = Link.PrinterPage.PaintRectLoMetric;
  const Document = FViewer.CreatePrintDocument;
  try
    Document.LayOut(PaintRect.Width, TenthsOfMillimetrePerInch);
    const PageHeight = Document.ToLayoutUnits(PaintRect.Height, TenthsOfMillimetrePerInch);
    const Expected = Document.Pages(PageHeight);

    Assert.IsTrue(Length(Expected) > 1, 'The document fills more than one page');
    Assert.AreEqual(Integer(Length(Expected)), Link.PageCount);
  finally
    Document.Free;
  end;
end;

procedure TMarkdownDevExpressReportLinkTests.Pages_LongDocument_FollowOneAnotherToTheEnd;
begin
  FViewer.Text := Paragraphs(ParagraphCount);
  const Link = AddLink;

  Link.RebuildReport;

  const RenderInfo = Link.RenderInfo;
  Assert.AreEqual(Single(0), RenderInfo.PageRenderInfos[0].Span.Top, 'The first page starts at the top');

  for var Index := 1 to Link.PageCount - 1 do
  begin
    Assert.AreEqual(RenderInfo.PageRenderInfos[Index - 1].Span.Bottom, RenderInfo.PageRenderInfos[Index].Span.Top,
      Format('Page %d starts where page %d ends', [Index + 1, Index]));
  end;

  const LastSpan = RenderInfo.PageRenderInfos[Link.PageCount - 1].Span;
  Assert.IsTrue(LastSpan.Bottom >= Link.Document.ContentHeight, 'The last page reaches the end of the document');
end;

procedure TMarkdownDevExpressReportLinkTests.Pages_TitleOnFirstPage_ShortensOnlyFirstPage;
begin
  FViewer.Text := Paragraphs(ParagraphCount);
  const Link = AddLink;
  Link.ReportTitle.Text := 'Release notes';
  Link.ReportTitle.Mode := tmOnFirstPage;
  Link.ReportFootnotes.Mode := fnmNone;

  Link.RebuildReport;

  const PaintRect = Link.PrinterPage.PaintRectLoMetric;
  const FirstPage = Link.RenderInfo.PageRenderInfos[0].DetailsInTenthsOfMillimetre;
  const SecondPage = Link.RenderInfo.PageRenderInfos[1].DetailsInTenthsOfMillimetre;

  Assert.IsTrue(FirstPage.Top > PaintRect.Top, 'The title takes room from the first page');
  Assert.AreEqual(PaintRect.Bottom, FirstPage.Bottom, 'The first page ends where the page does');
  Assert.IsTrue(SecondPage = PaintRect, 'The second page leaves the document the whole page');
end;

// The document asks the viewer for its images, so it must go with the viewer.
procedure TMarkdownDevExpressReportLinkTests.Component_ViewerFreed_DropsDocument;
begin
  FViewer.Text := ShortMarkdown;
  const Link = AddLink;
  Link.RebuildReport;
  Assert.IsNotNull(Link.Document, 'The report keeps the document it was built from');

  FreeAndNil(FViewer);

  Assert.IsNull(Link.Component, 'The link lets go of the viewer');
  Assert.IsNull(Link.Document, 'The link frees the document of the viewer');
end;

procedure TMarkdownDevExpressReportLinkTests.Component_OtherViewer_PrintsOtherViewer;
begin
  FViewer.Text := ShortMarkdown;
  const Link = AddLink;
  Link.RebuildReport;

  const OtherViewer = TMarkdownViewer.Create(nil);
  try
    OtherViewer.Text := OtherMarkdown;

    Link.Component := OtherViewer;
    Link.RebuildReport;

    Assert.AreEqual(OtherMarkdown, Link.Document.Text);
  finally
    OtherViewer.Free;
  end;

  Assert.IsNull(Link.Document, 'Freeing the other viewer frees its document too');
end;

// The renderer scales the bounds of the report to the device for every page.
// Scaling them back would round them a little further off with every page.
procedure TMarkdownDevExpressReportLinkTests.RenderPage_SeveralTimesAtLowResolution_KeepsBounds;
begin
  FViewer.Text := ShortMarkdown;
  const Link = AddLink;
  Link.ReportTitle.Text := 'Release notes';
  Link.ReportFootnotes.Text := 'Printed for the tests';
  Link.PrinterPage.PageHeader.CenterTitle.Text := 'Header';
  Link.PrinterPage.PageFooter.CenterTitle.Text := 'Footer';
  Link.RebuildReport;

  const RenderInfo = Link.RenderInfo;
  const Page = RenderInfo.PageRenderInfos[0];
  const PageSize = RenderInfo.PageSize;
  const TitleBounds = RenderInfo.TitleBounds;
  const FootnotesBounds = RenderInfo.FootnotesBounds;
  const TitleOffset = Page.TitleOffset;
  const FootnotesOffset = Page.FootnotesOffset;
  const PageHeaderBounds = Page.PageHeaderBounds;
  const PageFooterBounds = Page.PageFooterBounds;
  Assert.IsFalse(TitleBounds.IsEmpty, 'The report has a title');
  Assert.IsFalse(FootnotesBounds.IsEmpty, 'The report has footnotes');

  const Bitmap = Vcl.Graphics.TBitmap.Create;
  try
    Bitmap.SetSize(BitmapSize, BitmapSize);
    const Canvas = TFixedResolutionRenderCanvas.Create(Bitmap.Canvas, LowPixelsPerInch);
    try
      for var Render := 1 to RenderCount do
      begin
        Link.Renderer.RenderPageEx(Canvas, TRect.Create(0, 0, BitmapSize, BitmapSize), 0, 0, 1);
      end;
    finally
      Canvas.Free;
    end;
  finally
    Bitmap.Free;
  end;

  Assert.IsTrue(RenderInfo.PageSize = PageSize, 'Page size');
  Assert.IsTrue(RenderInfo.TitleBounds = TitleBounds, 'Title bounds');
  Assert.IsTrue(RenderInfo.FootnotesBounds = FootnotesBounds, 'Footnotes bounds');
  Assert.IsTrue(Page.TitleOffset = TitleOffset, 'Title offset');
  Assert.IsTrue(Page.FootnotesOffset = FootnotesOffset, 'Footnotes offset');
  Assert.IsTrue(Page.PageHeaderBounds = PageHeaderBounds, 'Page header bounds');
  Assert.IsTrue(Page.PageFooterBounds = PageFooterBounds, 'Page footer bounds');
end;

end.
