program Markdown4D.Vcl.DevExpress.Tests;

{$APPTYPE CONSOLE}

{$STRONGLINKTYPES ON}

uses
  Markdown4D.Vcl.DevExpress.ReportLink in '..\Source\Vcl\DevExpress\Markdown4D.Vcl.DevExpress.ReportLink.pas',
  Markdown4D.Vcl.DevExpress.ReportLink.Tests in 'Markdown4D.Vcl.DevExpress.ReportLink.Tests.pas',
  Markdown4D.Tests.Runner in 'Markdown4D.Tests.Runner.pas';

begin
  TMarkdownTestRunner.Run('dunitx-devexpress-results.xml');
end.
