# King Pig's ring: the picture four times as large. The band with rope and medallions is redrawn after the original (RECREATED), the rest is only enlarged. Used by tools/gen_ring.js
Add-Type -AssemblyName System.Drawing
$root=(Split-Path $PSScriptRoot -Parent); $b=[Drawing.Bitmap]::FromFile("$root\converted\187\tex\effects\fx_mesh\vfx_kingballoonfan.png"); $K=4
$o=New-Object Drawing.Bitmap 1024,512; $g=[Drawing.Graphics]::FromImage($o); $g.InterpolationMode="HighQualityBicubic"; $g.PixelOffsetMode="Half"; $g.SmoothingMode="AntiAlias"
$ia=New-Object Drawing.Imaging.ImageAttributes; $ia.SetWrapMode([Drawing.Drawing2D.WrapMode]::TileFlipXY)
$g.DrawImage($b,(New-Object Drawing.Rectangle 0,0,1024,512),0,0,256,128,[Drawing.GraphicsUnit]::Pixel,$ia)
function C($h){[Drawing.ColorTranslator]::FromHtml($h)}
function Br($h){New-Object Drawing.SolidBrush (C $h)}
function Rope($y0,$y1){ # original pixels
  $h=($y1-$y0)*$K; $rc=New-Object Drawing.Rectangle 0,([int]($y0*$K)),1024,([int]$h)
  $lg=New-Object Drawing.Drawing2D.LinearGradientBrush $rc,(C "#C98500"),(C "#C98500"),90; $cb=New-Object Drawing.Drawing2D.ColorBlend; $cb.Colors=(C "#B87400"),(C "#FFD22E"),(C "#F2B705"),(C "#A86400"); $cb.Positions=[single[]](0,0.35,0.65,1); $lg.InterpolationColors=$cb; $g.FillRectangle($lg,$rc)
  $g.SetClip($rc); $dark=New-Object Drawing.Pen (C "#8A4A00"),2.4; $light=New-Object Drawing.Pen (C "#FFEB7A"),2
  for($x=-32;$x -lt 1056;$x+=16){ $g.DrawBezier($dark,[single]$x,[single]($y0*$K),[single]($x+4),[single]($y0*$K+$h*.4),[single]($x+12),[single]($y0*$K+$h*.6),[single]($x+16),[single]($y1*$K)); $g.DrawBezier($light,[single]($x+4),[single]($y0*$K+3),[single]($x+7),[single]($y0*$K+$h*.4),[single]($x+13),[single]($y0*$K+$h*.55),[single]($x+17),[single]($y1*$K-6)) }
  $g.ResetClip() }
$rc=New-Object Drawing.Rectangle 0,56,1024,124; $g.FillRectangle((Br "#5A2800"),$rc)
Rope 15.6 23; Rope 36.6 44
$rc=New-Object Drawing.Rectangle 0,97,1024,46; $lg=New-Object Drawing.Drawing2D.LinearGradientBrush $rc,(C "#F6DC62"),(C "#C79A1E"),90; $cb=New-Object Drawing.Drawing2D.ColorBlend; $cb.Colors=(C "#FFF1A0"),(C "#EBC53C"),(C "#DDB430"),(C "#B98514"); $cb.Positions=[single[]](0,0.15,0.75,1); $lg.InterpolationColors=$cb; $g.FillRectangle($lg,$rc)
foreach($x in 11,30.5,52,73.5,93,114,133.5,155.5,175,196,215.5,236.5){ $cx=0; $cy=0; $R=21; $st=$g.Save(); $g.TranslateTransform($x*$K,120); $g.ScaleTransform(1,-1) # the model shows the band upside down
  $g.FillEllipse((Br "#7A4A05"),$cx-$R-1,$cy-$R-1,2*$R+2,2*$R+2); $g.FillEllipse((Br "#FFE36B"),$cx-$R+1,$cy-$R+1,2*$R-2,2*$R-2); $g.FillEllipse((Br "#A8740F"),$cx-$R+4,$cy-$R+4,2*$R-8,2*$R-8); $g.FillEllipse((Br "#E2B93A"),$cx-$R+5.5,$cy-$R+5.5,2*$R-11,2*$R-11)
  $d=Br "#7A4A05"; $l=Br "#FFF0A6"
  $cr=[Drawing.PointF[]]@((New-Object Drawing.PointF ($cx-7),($cy-6)),(New-Object Drawing.PointF ($cx-8),($cy-13)),(New-Object Drawing.PointF ($cx-3.5),($cy-9)),(New-Object Drawing.PointF $cx,($cy-14)),(New-Object Drawing.PointF ($cx+3.5),($cy-9)),(New-Object Drawing.PointF ($cx+8),($cy-13)),(New-Object Drawing.PointF ($cx+7),($cy-6))); $g.FillPolygon($d,$cr)
  $g.FillEllipse($d,$cx-11,$cy-6,22,18); $g.FillEllipse((Br "#F3CF52"),$cx-9.5,$cy-4.5,19,15); $g.FillEllipse($d,$cx-7.5,$cy-2.5,4,4); $g.FillEllipse($d,$cx+3.5,$cy-2.5,4,4); $g.FillEllipse($d,$cx-5,$cy+0.5,10,7.5); $g.FillEllipse((Br "#FFE57A"),$cx-4,$cy+1.5,8,5.5); $g.FillEllipse($d,$cx-2.7,$cy+3,1.8,2.6); $g.FillEllipse($d,$cx+0.9,$cy+3,1.8,2.6); $g.Restore($st) }
foreach($q in 85,183){ $rc=New-Object Drawing.Rectangle (($q-10)*$K),62,(20*$K),114; $lg=New-Object Drawing.Drawing2D.LinearGradientBrush $rc,([Drawing.Color]::FromArgb(0,255,255,220)),([Drawing.Color]::FromArgb(0,255,255,220)),0; $cb=New-Object Drawing.Drawing2D.ColorBlend; $cb.Colors=[Drawing.Color]::FromArgb(0,255,255,200),[Drawing.Color]::FromArgb(110,255,255,210),[Drawing.Color]::FromArgb(0,255,255,200); $cb.Positions=[single[]](0,0.5,1); $lg.InterpolationColors=$cb; $g.FillRectangle($lg,$rc) }
$o.Save("$root\roblox\fx\kingpigring.png")