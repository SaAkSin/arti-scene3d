# 아띠 Scene3D
> 3D 장면을 보여 주고, 그 안에서 입체를 그려 만들 수 있는 아띠 스튜디오 컴포넌트

폼에 `TSceneView`를 놓으면 하늘과 땅, 세 축이 있는 3D 화면이 나옵니다. 사용자는 마우스로 화면을 돌리고 옮기고 확대하며, 프로그램은 그 안에 면과 선을 그립니다. OpenGL 3.2를 쓰지만 프로그램이 OpenGL을 직접 부를 일은 없습니다.

`TSketchModeler`를 놓으면 사용자가 그 화면에서 선과 면을 그려 입체를 만듭니다. [아띠 스케치](https://github.com/SaAkSin/arti-sketch)가 이 컴포넌트로 만든 앱입니다.

## 설치

아띠 스튜디오의 **Component > Install Packages...**에서 `saaksin/arti-scene3d`를 설치합니다. 팔레트에 **3D** 쪽이 생기고, 컴포넌트마다 아이콘이 있습니다(`design/Scene3DReg.dcr`, 원본은 `design/icons`). VCL에 `wkScene`이 있는 아띠 스튜디오가 필요합니다.

폼에 놓지 않고 코드에서만 쓰려면 프로젝트에 더합니다.

```sh
arti add saaksin/arti-scene3d
```

## 사용 예

```pascal
uses
  Scene3D.Geometry, Scene3D.Painter, Scene3D.View;

procedure TForm1.FormCreate(Sender: TObject);
var
  Box: TBox3;
begin
  FMesh := TSceneMesh.Create;
  FMesh.AddConvex([Vector3(0, 0, 0), Vector3(1000, 0, 0), Vector3(1000, 800, 0),
    Vector3(0, 800, 0)], clWhite);
  Box.Clear;
  Box.Include(Vector3(0, 0, 0));
  Box.Include(Vector3(1000, 800, 0));
  SceneView1.Bounds := Box;
  SceneView1.ZoomExtents;
end;

procedure TForm1.SceneView1DrawScene(Sender: TObject; Painter: TScenePainter);
begin
  Painter.DrawMesh(FMesh);
end;
```

`TSceneMesh`, `TSceneLines`, `TSceneProfiles`, `TSceneCurves`, `TSceneStrokes`, `TScenePicture`, `TSceneTexture`, `TSceneText`는 바뀔 때만 그래픽 카드로 보내므로, 그릴 때마다 만들지 말고 만들어 둔 것을 다시 쓰세요. 다 쓰면 `Free`로 없앱니다.

## 그려서 만들기

`TSketchModeler`는 `TSceneView`에 그리기 도구를 더한 컨트롤입니다. 화면을 돌리고 확대하는 것은 그대로이고, 왼쪽 단추가 `Tool`에 정한 일을 합니다. 도구 단추와 메뉴는 프로그램이 만듭니다.

```pascal
uses
  Scene3D.Sketch.Editor, Scene3D.Sketch.Modeler;

procedure TForm1.PushPullButtonClick(Sender: TObject);
begin
  SketchModeler1.Tool := stPushPull;
end;

procedure TForm1.SketchModeler1Change(Sender: TObject);
begin
  HintLabel.Caption := SketchModeler1.ToolHint;
  MeasureLabel.Caption := SketchModeler1.MeasureName + ' ' + SketchModeler1.Measure;
end;

procedure TForm1.SaveButtonClick(Sender: TObject);
begin
  SketchModeler1.SaveToFile('house.ask');
end;
```

| 도구 | 값 |
| --- | --- |
| 선택, 지우개, 페인트 | `stSelect`, `stErase`, `stPaint` |
| 선, 호, 직사각형, 원, 다각형 | `stLine`, `stArc`, `stRectangle`, `stCircle`, `stPolygon` |
| 중심 호, 파이, 3점 호, 돌린 직사각형, 자유 그림 | `stCenterArc`, `stPie`, `stPointArc`, `stRotated`, `stFreehand` |
| 올가미 선택, 대칭 이동 | `stLasso`, `stMirror` |
| 축 옮기기 | `stAxes` |
| 태그 붙이기 | `stTag` |
| 밀기/끌기, 따라가기, 오프셋 | `stPushPull`, `stFollow`, `stOffset` |
| 경로를 따라 복사 | `stAlong` |
| 솔리드: 외부 셸, 교차, 결합, 빼기, 트림, 분할 | `stShell`, `stIntersect`, `stUnion`, `stSubtract`, `stTrim`, `stSplit` |
| 텍스처 위치: 면의 무늬를 옮기고 돌리고 늘리기 | `stTexture` |
| 이동, 회전, 배율 | `stMove`, `stRotate`, `stScale` |
| 단면 평면 | `stSection` |
| 지형: 격자, 솟게 하기, 자리 다지기, 선 입히기, 잘게 나누기, 모서리 뒤집기 | `stGrid`, `stLift`, `stStamp`, `stDrape`, `stDetail`, `stFlip` |
| 줄자, 각도기, 치수, 문자, 도면 축척 맞추기 | `stTape`, `stProtractor`, `stSize`, `stLabel`, `stCalibrate` |

- 그리는 동안 숫자를 치면 치수가 됩니다. 컨트롤에 초점이 있으면 저절로 됩니다.
- `Model.Units`는 길이를 적는 단위와 자릿수이고, `Editor.SetUnits`로 바꿉니다. 단위 없이 친 숫자도 이 단위로 읽습니다. `5' 3 1/2"`, `1.2m`처럼 단위를 붙이면 언제나 그 단위입니다. 안에서는 늘 밀리미터입니다.
- `Model.About`은 모델의 제목과 설명이고, `Editor.SetAbout`으로 바꿉니다. `.ask` 파일에 들어갑니다.
- 올가미는 시계 방향으로 돌면 걸친 것까지, 반대 방향으로 돌면 모두 들어온 것만 고릅니다.
- 대칭 이동 도구는 고른 것을 세 평면 가운데 하나로 뒤집습니다. 평면을 누르면 그 자리에서, 끌면 옮긴 자리에서 뒤집고, 화살표 키로도 됩니다. Option을 누르면 원래 것을 남깁니다.
- 축 도구는 원점, 빨간 축, 초록 축의 방향을 차례로 누릅니다. 방향을 정하기 전에 Option을 누를 때마다 빨강, 초록, 파랑의 차례로 다른 축의 방향을 정합니다. 같은 곳을 두 번 누르면 원점만 옮깁니다. 그 뒤로 그리는 방향, 달라붙기, 새 그룹의 방향이 그 축을 따릅니다. 축을 놓으면 선택 도구로 돌아갑니다. 단추로는 `Editor.AlignAxes`가 고른 면에 맞추고(파란 축은 보는 쪽으로, 빨간 축은 화면에서 가장 수평인 변을 따라 오른쪽으로 갑니다) `Editor.ResetAxes`가 처음대로 되돌립니다. `Editor.MoveAxes`는 축을 거리만큼 옮기고, 빨간 축, 돌아간 초록 축, 돌아간 파란 축 둘레로 차례로 돌립니다. `SetStandardView`와 `ecAxis`는 그 축을 따르고, 장면도 축의 위치를 기억합니다(`spAxes`). 그룹을 열면 그 그룹의 축이 보입니다. 프로그램에서는 `Model.Axes`를 읽습니다.
- 태그 도구는 누른 것에 `Editor.Tag`의 태그를 붙입니다. 0이면 태그를 뗍니다. Command(다른 운영체제에서는 Ctrl)로 누르면 누른 것의 태그를 가져오고, Shift는 같은 태그를 가진 것을 모두, Option은 같은 컴포넌트를 모두 바꿉니다. `TSketchTagList`에서 고른 태그가 저절로 `Editor.Tag`가 되고, 가져온 태그는 목록에서도 골라집니다. 마우스 아래에 있는 것의 태그는 `ToolHint`에 나옵니다. 프로그램에서는 `Model.TagSelected`, `ReplaceTag`, `TagPlacesOf`를 씁니다.
- 문자 도구는 가리킬 점과 글을 둘 곳을 차례로 누릅니다. 글을 물어보는 창은 프로그램이 `OnWrite`에서 엽니다. 처리하지 않으면 누른 것의 길이, 넓이, 이름이나 좌표를 적습니다.
- 원기둥의 옆면처럼 부드러운 모서리로 이어진 면들은 한 면처럼 선택되고 칠해집니다. 프로그램에서는 `Model.SurfaceOf`와 `SelectSurface`를 씁니다.
- 이동 도구는 원이나 다각형을 축 위의 네 점이나 꼭짓점에서 잡으면 크기를 바꾸고, 다른 곳을 잡으면 통째로 옮깁니다. 원기둥이나 기둥의 옆에서 같은 자리를 잡으면 위아래가 함께 바뀝니다. 호는 끝을 잡으면 다른 끝을 중심으로 돌거나 늘어나고, 가운데를 잡으면 높이가 바뀝니다. 프로그램에서는 `Scene3D.Sketch.Grip`을 씁니다.
- 원, 다각형, 호는 점 하나나 거기에 닿은 모서리, 면만 옮기거나 돌려도 통째로 따라가고 모양이 남습니다. 그래서 기둥이나 원기둥의 벽을 옮기면 전체가 벽이 보는 쪽으로 움직입니다. 호의 한쪽 끝만 움직이면 다른 끝을 중심으로 돌면서 늘어납니다. `MoveSelected`, `MovePoint`, `RotateSelected`, `ScaleSelected`가 모두 같습니다.
- 기둥이나 원기둥의 끝은 기둥 방향으로만 움직입니다. 위아래 크기가 다르면 어디로든 갑니다.
- 선이나 이동이 축을 따라가다가 모서리, 안내선, 면을 만나면 꼭 그 만나는 곳에서 끝납니다. 선은 앞서 누른 점과 나란한 곳에도 달라붙고, 그 점까지 점선이 보입니다.
- 이동은 면이 접히지 않는 방향으로만 됩니다. 면을 접으면서 옮기려면 화살표 키로 축을 고릅니다.
- 원기둥의 옆면처럼 둥근 면은 밀거나 당기지 않습니다.
- 경로를 따라 복사는 그룹이나 컴포넌트를 누르고 경로가 되는 모서리를 따라 마우스를 옮긴 뒤 누릅니다. 둘 다 미리 골라 두면 도구를 고르는 것으로 끝납니다. 코너마다, 세그먼트마다, 또는 경로 전체에 개수, 거리, 간격으로 늘어놓으며, `Editor.AlongStyle`에 정해 둡니다. 결과는 경로를 기억하는 컴포넌트라서 `Editor.ChangeAlong`으로 나중에 바꾸고 `Editor.UndoAlong`으로 원본과 경로를 되찾습니다. 안을 손으로 고치면 보통 컴포넌트가 됩니다. 화면 없이 할 때는 `Scene3D.Sketch.Along`을 씁니다. `FromStart`를 켜면 원본의 원점 대신 경로가 시작하는 자리를 기준으로 늘어놓습니다.
- 텍스처 위치 도구는 무늬가 있는 면을 누르면 무늬 한 장의 네 귀퉁이에 핀을 세웁니다. 무늬나 빨간 핀을 끌면 옮기고, 초록 핀은 돌리면서 크기를 바꾸고(Shift = 돌리기만), 파란 핀은 높이를 늘리거나 기울이고, 노란 핀은 일그러뜨립니다. `30`처럼 치면 그 각도만큼 돌고, `600,300`은 무늬의 가로와 세로, `2x`와 `/2`는 배율입니다. 단추로는 `Editor.ChangeTexture`로 돌리고 뒤집고 처음대로 되돌립니다. 둥근 면은 되돌리기만 됩니다. 화면 없이 계산할 때는 `Scene3D.Sketch.Texture`를 씁니다.
- 페인트 도구는 원기둥의 옆면처럼 둥글게 이어진 면이면 무늬를 호의 길이대로 이어서 감습니다. Command(다른 운영체제에서는 Ctrl)로 누르면 재질을 가져오는데, 무늬를 옮겨 둔 면에서 가져오면 그 자리도 함께 가져와 다음 면으로 이어집니다. Shift는 같은 재질을 모두, Option은 이어진 같은 재질만, 둘을 함께 누르면 이어진 물체 안의 같은 재질을 바꿉니다. `Editor.ProjectTexture`로 투영된 무늬로 만들면 가져와 칠할 때 모든 면을 한 방향으로 지나갑니다. 프로그램에서는 `Model.MaterialAt`과 `PaintFaces`를 씁니다.
- `Editor.Copy`, `Cut`, `Paste`는 고른 것을 복사하고 잘라내고 붙입니다. `Paste`는 마우스에 매달려 있다가 누른 곳에 놓이고, `Paste(True)`는 원래 있던 자리에 놓습니다. 다른 파일을 연 뒤에도 붙일 수 있고, 필요한 재질과 태그와 컴포넌트가 함께 갑니다. 여러 모델 사이에서 직접 옮길 때는 `Model.TakeSelected`, `AdoptClip`, `PutClip`을 씁니다.
- `Editor.MeetSelected`는 고른 면이 다른 면을 지나는 곳에 모서리를 그립니다. 상대는 모델 전체(`mrModel`), 열려 있는 그룹 안(`mrContext`), 고른 것끼리(`mrSelection`) 중에서 고릅니다.
- `Editor.LockSelected`로 잠근 그룹과 컴포넌트는 옮기거나 지우거나 열 수 없고, 칠하거나 숨기거나 태그와 그림자를 바꿀 수도 없습니다. 이름과 해치는 바꿀 수 있습니다. `Editor.InvertSelection`은 고른 것을 뒤집고, `Editor.Purge`는 쓰지 않는 컴포넌트, 재질, 태그를 지웁니다.
- 솔리드 도구는 빈틈없이 닫힌 그룹이나 컴포넌트 두 개를 차례로 누릅니다. 빼기와 트림은 먼저 누른 것이 나중에 누른 것을 자릅니다. 외부 셸, 교차, 결합은 여러 개를 고른 채로 도구를 바꾸면 바로 계산합니다. 원래 모서리는 재질, 태그, 숨김을 그대로 지니고, 잘려서 생긴 모서리는 자른 그룹의 재질을 받습니다. 결과의 이름은 `결합`, `차이`처럼 한 일입니다.
- 단면 평면은 누른 면과 나란히 놓입니다. 화살표 키로 축에 맞추고 Shift로 방향을 고정합니다. 여러 개를 놓아도 자르는 것은 하나뿐이고, 테두리를 두 번 누르면 켜지거나 꺼집니다.
- 그룹 만들기, 숨기기, 실행 취소처럼 단추로 하는 일은 `Editor`에 있습니다.
- 그린 것은 `Model`(`TSketchModel`)에 있습니다. 프로그램이 직접 고칠 때는 `Editor.BeginStep`과 `EndStep` 사이에서 하면 한 번에 실행 취소됩니다.
- 화면 없이 계산만 할 때는 `TSketchModel`만 써도 됩니다. 길이는 밀리미터입니다.
- `ShowFigure`를 끄면 크기를 가늠하게 서 있는 사람이 사라집니다.
- 도구의 안내 글과 오류 글은 한국어입니다.

## 단면

단면 평면은 모델에 들어 있고, 이동과 회전, 복사, 실행 취소, 장면, `.ask` 파일에 함께 따라갑니다.

```pascal
with SketchModeler1 do
begin
  Editor.BeginStep;
  Index := Model.AddSection(NewSection(Vector3(0, 0, 1200), Vector3(0, 0, -1)));
  Editor.EndStep;
  Editor.LookAtSection(Index);   { 자른 면을 똑바로 봅니다 }
  Editor.ToggleSection(Index);   { 켜고 끕니다 }
  Editor.GroupSection(Index);    { 잘린 모양을 그룹으로 만듭니다 }
end;
```

- 방향(`Normal`)은 남는 쪽을 가리킵니다. 새 평면은 놓자마자 자릅니다.
- `Model.Style`의 `Sections`는 평면 보이기, `Cuts`는 자르기, `CutWidth`와 `CutLineColor`는 잘린 선의 굵기(픽셀)와 색, `CutFill`과 `CutColor`는 잘린 곳 채우기와 그 색입니다.
- 평면의 네 모서리에는 남는 쪽을 가리키는 둥근 기호가 붙고, 그 안에 `Symbol`의 글자가 들어갑니다. 기호의 크기는 모델의 크기를 따르고, 멀리서 보면 함께 작아집니다.
- 화면 없이 잘린 선과 넓이만 구할 때는 `Scene3D.Sketch.Cut`의 `CutModel`과 `FillCut`을 씁니다. 열린 면은 선만 나오고 채워지지 않습니다. 숨긴 면은 선을 그리지 않지만 채울 곳을 셈할 때는 들어갑니다.
- 직접 그리는 것도 자르려면 `Painter.BeginCut`과 `EndCut` 사이에서 그립니다.
- 안내선도 잘립니다. 바닥에 깐 도면은 잘리지 않습니다. 치수와 라벨은 반으로 잘리지 않고, 재는 점이 잘려 나가면 통째로 보이지 않습니다. 안내선의 색은 `GuideColor`이고, `TSketchGuide.Dotted`를 켜면 긴 점선 대신 점으로 그립니다.
- 그룹이나 컴포넌트 안에도 단면을 놓을 수 있습니다. 그 단면은 그 안에 있는 것만 자르고, 안쪽과 바깥쪽의 단면은 함께 자릅니다. 열린 그룹의 단면이 `Model.Sections`에 있고, 한 그룹에서는 하나만 자릅니다.

### 해치

잘린 곳을 재료에 맞는 무늬로 채웁니다. 그룹과 컴포넌트, 재질, 단면 평면, 스타일이 저마다 해치를 가질 수 있습니다.

```pascal
Hatches := UsualHatches;                       { 벽돌, 콘크리트, 단열재 등 }
Hatches := ReadHatches('brick.pat');           { .pat, .skh, .png, .jpg }
Editor.BeginStep;
Model.HatchSelected([Hatches[0]]);             { nil이면 해치를 뗍니다 }
Editor.EndStep;
Style := Model.Style;
Style.Hatch := [Hatches[0]];                   { 나머지 모두 }
Editor.SetStyle(Style);
```

- 자기 해치가 있으면 그것을, 없으면 자기 재질의 해치를 씁니다. 둘 다 없으면 바깥 그룹으로 나가며 같은 순서로 찾고, 그다음이 단면 평면, 마지막이 스타일입니다. `Style.OnlyHatch`를 켜면 모두 스타일의 해치로 채웁니다.
- 무늬의 1은 25.4mm이고 `ScaleX`와 `ScaleY`를 곱합니다. `Angle`만큼 먼저 돌린 다음 늘립니다. 그림 무늬는 가로세로가 25.4mm이고 돌아가지 않습니다. 무늬는 모델의 원점에서 시작하므로 잘린 것을 옮겨도 무늬는 제자리에 있습니다.
- 무늬의 선은 `Style.CutLineColor`로 그리고 굵기는 늘 1픽셀입니다. 바탕은 해치의 `Color`이고, 스타일의 해치만 `Style.CutColor`를 씁니다.
- `Model.Hatches`는 모델에 있는 해치를 모두 돌려주고, `Model.ReplaceHatch`는 한 해치를 쓰는 곳을 모두 바꿉니다.

`TSketchHatchList`를 폼에 놓고 `Modeler`에 `TSketchModeler`를 넣으면 모델에 있는 해치와 기본 해치가 견본과 함께 보입니다. 모델이 바뀌면 `UpdateHatches`를 부릅니다.

```pascal
SketchHatchList1.AddFile('brick.skh');
SketchHatchList1.GiveSelected;       { 고른 것에. GiveMaterial은 재질에, GiveStyle은 스타일에 }
```

견본만 따로 그릴 때는 `Scene3D.Sketch.HatchFiles`의 `DrawHatch`를 씁니다.

## 카메라

`TSceneView.Camera`(`TCamera3D`)를 고친 뒤에는 `CameraChanged`를 부릅니다.

```pascal
with SceneView1 do
begin
  Camera.LookAt(Eye, Target);
  Camera.LookLevel;      { 2점 투시. 세로로 곧은 선이 화면에서도 세로로 곧습니다 }
  CameraChanged;
end;
```

- 2점 투시에서는 화면 이동과 확대가 눈을 그대로 두고 그림만 옮깁니다. 궤도나 `LookStraight`가 보통 원근으로 되돌립니다. 지금 그런지는 `Camera.Flat`으로 봅니다.
- `Camera.Ratio`에 가로세로 비율을 넣으면 화면에 그 비율의 틀이 생기고 바깥은 어두워집니다. 0이면 틀이 없습니다.
- 평행 투시에서 `Camera.SetFront`는 그보다 앞에 있는 것을 뺍니다.
- 장면은 이것들을 모두 기억하고 `.ask` 파일에 저장됩니다.
- 장면이 무엇을 기억할지는 장면마다 고릅니다. `Model.SceneParts(Index)`로 보고 `SetSceneParts`로 바꿉니다. 빼 둔 것은 그 장면으로 옮겨 가도 그대로 남습니다.

## 안개, 배경 그림, 땅

모두 `Model.Style`에 있어서 장면마다 다르게 기억하고 `.ask` 파일에 저장됩니다.

```pascal
Style := Model.Style;
Style.Fog.Shown := True;       { 먼 것이 땅의 색으로 흐려집니다 }
Style.Fog.First := 5000;       { 눈에서 5m부터 20m까지. -1이면 모델이 시작하고 끝나는 곳 }
Style.Fog.Last := 20000;
Style.GroundHaze := 50;        { 땅이 지평선 쪽으로 갈수록 하늘과 섞이는 정도(%) }
Mark := NewMark('하늘', ReadFile('sky.jpg'));
Mark.Behind := True;           { 모델 뒤. False이면 모델 앞 }
Style.Marks := [Mark];
Editor.SetStyle(Style);
```

- 안개의 색은 `Fog.OwnColor`를 켜야 `Fog.Color`를 따릅니다. 안개가 있으면 하늘, 땅, 뒤에 놓인 그림은 보이지 않습니다.
- 그림(`TSketchMark`)은 화면을 채우거나(`mlStretch`), 바둑판처럼 깔거나(`mlTile`), 한 곳에 놓거나(`mlPlace`, `Position`은 왼쪽 위 0부터 오른쪽 아래 8까지), 카메라의 틀에 맞춥니다(`mlFrame`). `Marks`를 고칠 때는 먼저 `Copy`로 복사합니다.
- `SkyPicture`에 가로가 세로의 두 배인 360도 사진(PNG, JPEG)을 넣으면 하늘과 땅 대신 모델을 둘러쌉니다. 사진의 가운데가 빨간 축 쪽이고, `SkyTurn`(도)으로 돌립니다. 직접 그릴 때는 `Painter.DrawAround`를 씁니다.
- `SkyPicture`에 빛이 담긴 `.hdr`(Radiance)이나 `.exr`(OpenEXR) 파일을 넣으면 `Faces`가 `fsReal`인 모델을 그 빛이 비춥니다. SketchUp의 환경과 같은 규칙이라, 거칠기와 금속성에 따라 사진이 비치는 정도도 같습니다. `SkyUse`로 배경(`suPicture`)이나 빛(`suLight`)만 쓰고, `SkyPower`와 `LightPower`로 배경의 밝기와 빛의 세기를 정합니다. `SunInSky`를 켜면 해가 사진의 `SunAcross`(왼쪽 0부터 오른쪽 1), `SunUp`(아래 -1부터 위 1)에 놓이고 사진과 함께 돕니다.
- 직접 그릴 때는 `Scene3D.Light`의 `TLightPicture`로 파일을 읽어 `TSceneLight.SetPicture`에 넣고, `Painter.DrawAround`로 배경을, `Painter.LightAround`로 빛을 씁니다. `TSceneLook.Real`을 켠 메시만 그 빛을 받습니다.
- `Ground`를 끄면 땅 아래의 것도 보입니다. 다만 땅에 진 그림자는 SketchUp처럼 그 아래의 것을 가립니다.
- 직접 그리는 것은 `Painter.BeginFog`와 `EndFog` 사이에서 그리면 함께 흐려집니다. 화면에 붙는 그림은 `DrawBackdrop`으로 그립니다.

## 어두운 구석

방의 구석이나 물건이 바닥에 닿은 자리처럼 면이 서로 가까운 곳을 조금 어둡게 그립니다. SketchUp의 주변 폐색(Ambient Occlusion)과 같은 모양이고, 해나 그림자를 켜지 않아도 됩니다.

```pascal
Style := Model.Style;
Style.Corners.Shown := True;
Style.Corners.Distance := 500;   { 이 거리(mm) 안에 다른 면이 있으면 어두워집니다 }
Style.Corners.Strength := 0.6;   { 0에서 1까지 }
Editor.SetStyle(Style);
```

- 장면마다 다르게 기억하고 `.ask` 파일에 저장됩니다.
- 와이어프레임과 X-레이에서는 보이지 않습니다. 비치는 면은 어두워지지 않습니다.
- 켜면 모델을 한 번 더 그립니다. 그래픽 카드가 하지 못하면 보통 때처럼 그립니다.
- 직접 그릴 때는 `Painter.BeginCorners`가 True를 돌려주면 면을 모두 그리고 `EndCorners`를 부른 뒤, 같은 것을 다시 그립니다.

## 손으로 그린 듯한 선

```pascal
uses Scene3D.Sketch.Strokes;

Style := Model.Style;
Style.Strokes := HandStrokes(0);                { 연필. 이름은 HandStrokeName, 개수는 NumHandStrokes }
Style.Extensions := 6;                          { 모서리가 끝을 조금 지나갑니다 }
Editor.SetStyle(Style);

Style.Strokes := Default(TSketchStrokes);       { 다시 보통 선으로 }
```

- 모서리 하나에 획 그림 하나를 늘여서 그립니다. 원과 호는 여러 모서리를 한 획으로 잇습니다.
- 그림은 직접 만들 수도 있습니다. 흰 바탕에 검은 획을 왼쪽에서 오른쪽으로 그리고, `Items`에 어느 길이(픽셀)의 모서리에 쓸지와 함께 넣습니다. 길이가 같은 그림이 여럿이면 번갈아 씁니다.
- `Width`는 그림이 화면에서 차지하는 높이(픽셀)입니다. 화면 대각선의 `Least`배보다 짧은 모서리는 그리지 않고, `Full`배까지는 흐리게 그립니다.
- 굵은 윤곽선은 두 면이 만나는 모서리에만 생깁니다. 셋 이상이 만나는 모서리는 어느 면도 거기서 끝나지 않으므로 보통 굵기입니다.
- `Profiles`를 끄면 둥근 면의 윤곽선도 그리지 않습니다. 획이 있을 때는 그립니다.
- 원근이 있으면 윤곽선의 두께 가운데 면 위에 놓이는 절반은 면에 가려집니다. 그래서 `ProfileWidth`가 3이면 2픽셀쯤으로 보입니다.
- 부드러운 모서리에서 둥근 면이 끝나면(뚜껑 없는 관의 끝) 어디에서 보아도 윤곽선이 생깁니다. 거의 평평한 지형의 끝에는 생기지 않습니다.
- 비치는 면은 재질과 상관없이 먼 것부터 그립니다. 한 화면에 60,000개가 넘으면 재질별로 묶어서 그립니다.
- 획이 있으면 `ProfileWidth`와 `Ends`는 쓰지 않습니다. `Profiles`를 켜면 윤곽선이 1.25배 굵어집니다.
- 점선, 고른 모서리, 벡터로 인쇄하는 선은 보통 선으로 나옵니다.
- 직접 그릴 때는 `TSceneStrokes`를 `TSceneEnds.Strokes`에 넣어 `DrawLines`에 넘깁니다. 이어진 곡선은 `TSceneCurves`에 담아 `DrawCurves`로 그립니다.

## 가까운 모서리와 모서리의 색

```pascal
Style := Model.Style;
Style.NearWidth := 6;          { 가까운 모서리를 6픽셀쯤까지 굵게 그립니다. 0이면 모두 같은 굵기입니다 }
Style.EdgeColors := ecAxis;    { 축과 나란한 모서리를 빨강, 초록, 파랑으로 그립니다 }
Editor.SetStyle(Style);
```

- `EdgeColors`가 `ecMaterial`이면 모서리를 그 재질의 색으로 그립니다. 재질이 없는 모서리는 그것이 든 그룹이나 컴포넌트의 재질을 따르고, 그것도 없으면 `EdgeColor`입니다. 재질은 `Model.PaintEdge`로 넣거나, 모서리를 고른 뒤 페인트 도구로 누릅니다.
- 0.24.0까지 있던 `AxisEdges`는 `EdgeColors := ecAxis`로 바뀌었습니다. 저장한 파일은 그대로 읽습니다.
- 굵기는 모서리 가운데의 거리로 정합니다. 모델의 가운데보다 멀리 있는 모서리는 굵어지지 않습니다.
- 손으로 그린 듯한 선은 굵기를 바꾸지 않습니다.
- 직접 그릴 때는 `TSceneEnds`의 `NearWidth`, `First`, `Last`, `ByAxis`에 넣어 `DrawLines`에 넘깁니다.

## 태그별 색

```pascal
Tag := Model.Tags[1];
Tag.Color := $3C78E6;          { 새 태그는 서로 다른 색으로 만들어집니다 }
Model.ChangeTag(1, Tag);

Style := Model.Style;
Style.ByTag := True;           { 재질 대신 태그의 색으로 칠합니다 }
Editor.SetStyle(Style);
```

- 태그가 없는 면은 그것이 든 그룹의 태그를 따르고, 거기에도 없으면 `Model.UntaggedColor`입니다.
- 모서리, 안내선, 치수도 태그의 색으로 보입니다. 무늬와 투명도는 쓰지 않습니다.

## 점선과 치수 끝

```pascal
Tag := Model.Tags[1];
Tag.Pattern := lpDashDot;      { 이 태그의 모서리를 일점쇄선으로 그립니다 }
Model.ChangeTag(1, Tag);

Style := Model.Style;
Style.HiddenEdges := True;     { 숨긴 모서리와 면, 부드러운 모서리를 점선과 그물로 보입니다 }
Style.HiddenObjects := True;   { 숨긴 그룹과 컴포넌트를 그물로 보입니다 }
Model.Style := Style;
```

- 그룹이나 컴포넌트를 연 동안 바깥은 흐리게 보입니다. `Style.HideRest`는 나머지를, `Style.HideAlike`는 같은 컴포넌트의 다른 자리를 숨기고, 숨긴 것에는 달라붙지도 않습니다. `RestColor`와 `AlikeColor`는 얼마나 진하게 남는지이고 0은 흰색, 1은 그대로입니다.
- 점선의 종류는 `Scene3D.Geometry`의 `TLinePattern`에 있고, 한 칸의 길이는 화면의 픽셀입니다. 인쇄와 PDF, SVG, DXF에서는 한 픽셀이 종이의 0.25mm입니다.
- 직접 그릴 때는 `TSceneProfiles.AddLine`에 `Pattern`을 넘깁니다.
- 숨긴 것이 보이는 동안에는 누르고 고를 수도 있습니다. `Editor.ShowSelected`가 고른 것만 다시 보이게 합니다. 그림자는 만들지 않습니다.
- 치수 하나의 끝 모양은 `TSketchSize.Ends`입니다. 화살표, 열린 화살표, 빗금, 점, 없음 가운데 고릅니다.
- 길이 치수의 `TSketchSize.Along`이 켜져 있으면 글이 치수선 옆에 치수선과 같은 면으로 눕습니다. 꺼져 있으면 치수선의 틈에서 늘 화면을 바라봅니다. `Editor.EndSizes`와 `Editor.LaySizes`는 고른 치수를 한 단계로 바꾸고, 다음에 그리는 치수도 그렇게 만듭니다.
- 치수와 문자의 글꼴은 `TSketchSize.Font`에 있고, 비워 두면 보통 글꼴입니다. 색은 `Paint`의 재질을 따르며, 페인트 도구로 글자를 눌러도 됩니다.
- `NewFixedLabel(X, Y, 글)`은 화면에 고정된 글을 만듭니다. 자리는 왼쪽 위 0에서 오른쪽 아래 1까지입니다. 문자 도구로 빈 곳을 누르면 같은 것이 생깁니다.

## 3D 글자

글꼴의 윤곽선으로 입체 글자를 만듭니다. macOS에서는 Core Text, 윈도우즈에서는 GDI, 리눅스에서는 Pango를 쓰며, 글꼴에 없는 글자는 시스템이 다른 글꼴에서 찾습니다.

```pascal
Style := DefaultLetters;
Style.Text := '아띠 스케치';
Style.Height := 300;     { 대문자의 높이 }
Style.Thickness := 50;   { 0이면 평평합니다 }
SketchModeler1.Editor.PlaceLetters(Style);
```

- `PlaceLetters`는 사용자가 놓을 곳을 누를 때까지 마우스를 따라다니며 보여 줍니다. 벽을 누르면 벽에 똑바로 붙습니다. 글자가 아닌 것은 `PlaceContent`로 놓습니다.
- 놓은 글자는 다시 고칠 수 있습니다. `Editor.SelectedLetters`가 고른 글자의 내용과 글꼴을 돌려주고, `Editor.ChangeLetters`가 같은 자리에서 바꿉니다. 글자 안의 면이나 모서리를 손으로 고치면 그때부터는 보통 컴포넌트입니다.
- 글자는 닫힌 입체라서 솔리드 도구로 새기거나 뚫을 수 있습니다.
- 화면 없이 만들 때는 `Model.AddPlaced`로 자리를 정해 넣습니다.

## 지형

등고선이나 평평한 격자로 땅을 만들고, 솟게 하거나 파고, 건물 자리를 다지고, 도로 선을 입힙니다.

| 도구 | 쓰는 법 |
| --- | --- |
| `stGrid` | 두 모퉁이를 누르거나 첫 모퉁이를 누른 뒤 `10000,8000`처럼 칩니다. 누르기 전에 친 숫자는 눈금 간격입니다. |
| `stLift` | 가운데를 누르고 위나 아래로 옮긴 뒤 다시 누르거나 높이를 칩니다. 누르기 전에 친 숫자는 반경입니다. |
| `stStamp` | 건물을 누르고 지형을 누른 뒤 높이를 정합니다. 건물의 바닥 높이에 달라붙습니다. 지형을 누르기 전에 친 숫자는 둘레 비탈의 너비입니다. |
| `stDrape` | 입힐 선을 골라 두고 지형을 누릅니다. 선은 바로 위나 아래로 내려앉고, 원래 선도 남습니다. |
| `stDetail` | 누른 지형의 삼각형을 잘게 나눕니다. 그룹 안에서 면을 골라 두면 그곳만 나눕니다. |
| `stFlip` | 두 삼각형 사이의 모서리를 반대쪽 대각선으로 바꿉니다. |

- 등고선으로 만들 때는 높이가 다른 선들을 골라 두고 `Editor.MakeTerrain`을 부릅니다. 선이 모자라면 `False`가 돌아오고 `ToolHint`가 까닭을 알려 줍니다.
- 지형이 그룹 안에 있으면 열지 않고 바로 고칩니다. 컴포넌트라면 복사본도 함께 바뀝니다.
- 지형은 한 자리에 높이가 하나인 면입니다. 똑바로 선 벽과 처마 아래는 바뀌지 않습니다.
- 화면 없이 만들고 고칠 때는 `Scene3D.Sketch.Terrain`의 `GridTerrain`, `ContourTerrain`, `TTerrain`을 씁니다.

```pascal
Terrain := TTerrain.Create(GridTerrain(20000, 15000, 500));
try
  Terrain.Lift(Vector3(8000, 6000, 0), 4000, 1500);   { 가운데, 반경, 높이 }
  Editor.BeginStep;
  Model.AddPlaced(True, '지형', Terrain.Content, NoPlace3);
  Editor.EndStep;
finally
  Terrain.Free;
end;
```

## 가져오기와 내보내기

| 하는 일 | 파일 | `TSketchModeler` |
| --- | --- | --- |
| 3D 모델 가져오기 | `.obj`, `.stl`, `.glb`, `.gltf`, `.dae`, `.ask` | `ImportModel` |
| 3D 모델 내보내기 | `.obj`, `.stl`, `.glb`, `.dae`, `.dxf` | `ExportModel` |
| 보이는 화면을 그림으로 | `.png`, `.jpg`, `.bmp` | `ExportPicture` |
| 보이는 화면을 선으로 된 도면으로 | `.pdf`, `.svg`, `.dxf` | `ExportPlot` |
| 잘린 모양만 도면으로 | `.pdf`, `.svg`, `.dxf` | `ExportSection` |

```pascal
SketchModeler1.ImportModel('chair.glb');
SketchModeler1.ExportModel('house.obj');
SketchModeler1.ExportPicture('house.png', 3840, 2160);
Page := DefaultPage;     { A4 가로 }
Page.Scale := 100;       { 1:100, 0이면 종이에 가득 찹니다 }
SketchModeler1.ExportPlot('house.pdf', Page);
```

- 가져온 것은 컴포넌트 하나로 들어오고 선택됩니다. 한 평면에 있는 삼각형들은 한 면으로 합치고, 둥근 면의 모서리는 부드럽게 만듭니다. `TImportOptions.Merge`를 끄면 삼각형 그대로 둡니다.
- STL에는 길이의 단위가 없고 OBJ에도 대개 없습니다. `KnowsUnit`이 `False`이면 사용자에게 물어 `UnitSize`에 적습니다. 정하지 않으면 1을 1mm로 읽습니다.
- 숨긴 것은 내보내지 않습니다. 앞면에 재질이 없고 뒷면에만 있으면 뒷면의 재질을 씁니다. OBJ와 DAE의 그림은 옆의 `이름_textures` 폴더에 들어갑니다.
- 압축된 glTF(Draco, Meshopt)와 움직임, 뼈대는 읽지 않습니다.
- 도면은 면 뒤에 가려진 선을 지우고, 단면은 굵게, 바깥 윤곽은 중간 굵기로 그립니다. 원근 없이(`pkParallel`) 볼 때만 축척이 있습니다. 치수의 글자는 종이에서 2.5mm입니다. 안내선과 바닥에 깐 도면은 나오지 않습니다.
- `ExportSection`은 켜진 단면이 자른 선과 채움, 해치만 내보냅니다. 단면을 똑바로 본 모양이라 원근으로 보고 있어도 축척이 있습니다. `AsSeen`을 켜면 보이는 방향 그대로 내보냅니다. 잘린 것이 없으면 `ESketchError`를 일으킵니다.
- 도면에는 그림으로 된 해치가 그 바탕색으로만 나옵니다.
- 화면 없이 할 때는 `Scene3D.Sketch.Import`의 `ReadModel`, `Scene3D.Sketch.Export`의 `ExportModel`, `Scene3D.Sketch.Plot`의 `PlotModel`, `Scene3D.Sketch.PlotFiles`의 `SavePlot`을 씁니다.
- 그림만 비트맵으로 받을 때는 `Editor.TakePicture`를, `TSceneView`에서는 `CopyTo`를 씁니다. 한 변은 8192픽셀까지입니다.

## 인쇄

`TSketchPrinter`를 폼에 놓고 `Modeler`에 `TSketchModeler`를 넣습니다. 보이는 화면을 그림(`pcPicture`)이나 가려진 선을 지운 도면(`pcLines`)으로 인쇄합니다. 종이보다 크면 여러 장에 나눕니다.

```pascal
SketchPrinter1.Contents := pcLines;
SketchPrinter1.Scale := 50;                        { 1:50, 0이면 한 장에 가득 찹니다 }
if PrinterSetupDialog1.Execute then                { 종이와 방향 }
  SketchPrinter1.Print;                            { 시스템의 인쇄 창에서 미리 보고 인쇄 }
```

- 축척은 원근 없이(`pkParallel`) 볼 때만 있습니다. `HasScale`로 알 수 있고, 없으면 한 장에 가득 채웁니다.
- 직접 미리 보여 주려면 `Prepare`를 부른 뒤 `PageCount`장을 `DrawPage(Canvas, Page, Rect)`로 그립니다. `Rect`는 종이에서 인쇄되는 부분이고 크기는 `PageWidth` × `PageHeight`mm입니다.
- 종이는 `Vcl.Printers`의 `Printer`를 따릅니다. 시스템의 인쇄 창에서 다른 종이로 바꾸면 장 전체가 그 종이에 맞게 커지거나 작아져 축척이 달라집니다. 종이는 `TPrinterSetupDialog`로 먼저 고릅니다.
- 리눅스에서는 아띠 스튜디오의 VCL에 인쇄가 없어 `Print`가 오류를 냅니다. 미리 보기는 됩니다.

## 장면 재생

`TSketchTour`를 폼에 놓고 `Modeler`에 `TSketchModeler`를 넣으면 장면 사이를 옮겨 다닙니다.

```pascal
SketchTour1.ShowScene(2);     { 두 번째 장면으로 부드럽게 옮겨 갑니다 }
SketchTour1.Play;             { 모든 장면을 차례로 보여 줍니다 }
SketchTour1.Pause;            { Play를 부르면 이어서 갑니다 }
SketchTour1.Stop;

Tour := Model.Tour;
Tour.MoveTime := 3;           { 다음 장면으로 가는 시간과 머무는 시간, 초 }
Tour.StayTime := 1;
Tour.Loops := False;          { 마지막 장면에서 멈춥니다 }
Model.Tour := Tour;
```

- `Tour.Moves`를 끄면 카메라가 움직이지 않고 바로 다음 장면이 됩니다. 이 설정은 `.ask` 파일에 저장되고, 실행 취소와는 상관이 없습니다.
- 장면 하나를 빼거나 그 장면만 다른 시간으로 보여 주려면 `Model.SetSceneTour`를 씁니다.
- 카메라는 두 시선이 가장 가까운 곳을 중심으로 돕니다. 그래서 같은 건물을 보는 두 장면 사이에서는 건물 둘레를 돕니다. 계산만 필요하면 `Scene3D.Sketch.Look`의 `CameraBetween`을 씁니다.
- 사용자가 화면을 돌리거나 옮기면 저절로 멈춥니다. 모델을 고치거나 저장하기 전에는 `Finish`를 부릅니다. 가던 길의 끝으로 바로 갑니다.
- 장면이 바뀌거나 재생과 멈춤이 바뀌면 `OnChange`가 불립니다. 지금 장면은 `Current`이고 1부터 셉니다. 장면을 더하거나 지운 뒤에는 프로그램이 `Current`를 정합니다.
- `Duration`이 전체 시간이고, `ShowAt(초)`가 그 순간의 화면을 보여 줍니다.

## 애니메이션 파일

`TSketchFilm`은 장면을 차례로 보여 주는 화면을 비디오로 저장합니다. 시간은 `Model.Tour`를 따르고, 보던 화면과 모델은 그대로입니다.

```pascal
SketchFilm1.Modeler := SketchModeler1;
SketchFilm1.PixelWidth := 1920;
SketchFilm1.PixelHeight := 1080;
SketchFilm1.SaveToFile('집.mp4');         { OnProgress에서 Goes를 끄면 멈추고 False }
```

- `.mp4`(H.264)는 macOS에서만 만들고 너비와 높이가 짝수여야 합니다. `.avi`(그림마다 JPEG)와 번호 붙은 그림(`집0001.png`, `.jpg`)은 어디에서나 됩니다. 되는 것은 `Scene3D.Sketch.FilmFiles`의 `FilmEndings`가 알려 줍니다.
- `Rate`는 1초의 그림 수, `LineScale`은 선과 글자의 굵기, `LoopsBack`은 마지막에 첫 장면으로 돌아갈지입니다. 길이는 `Duration`과 `PictureCount`로 미리 압니다.
- 멈추거나 실패하면 쓰던 파일은 지워지고, 같은 이름으로 있던 파일은 남습니다.
- 한 순간의 그림만 볼 때는 `TakePicture(Bitmap, 초)`를, 내보내기 전에 작게 미리 볼 때는 `TakePreview(Bitmap, 초, 너비, 높이)`를 씁니다. 장면을 바꾸어 가며 그림을 여러 장 받을 때는 `Editor.BeginPictures`와 `EndPictures` 사이에서 `PictureModel`을 고칩니다.

## 사진 일치

`TSketchPhotoMatch`를 폼에 놓고 `Modeler`에 `TSketchModeler`를 넣으면 사진을 찍은 자리를 찾아, 사진 위에 모델을 그대로 겹쳐 그릴 수 있습니다.

```pascal
SketchPhotoMatch1.New('집.jpg');   { 사진이 담긴 새 장면을 만들고 맞추기 시작합니다 }
SketchPhotoMatch1.Edit(2);         { 두 번째 장면의 사진을 이어서 맞춥니다 }
SketchPhotoMatch1.Finish;          { 끝냅니다. 실행 취소 한 번에 되돌아갑니다 }
```

- 사용자는 빨간 막대 두 개를 빨간 축과 나란한 모서리에, 초록 막대 두 개를 초록 축과 나란한 모서리에 맞춥니다. 같은 색 막대가 만나는 두 점에서 카메라의 방향과 화각이 나옵니다. 노란 점은 원점이고, 축을 끌면 크기가 바뀝니다.
- 맞추는 동안에는 도구 대신 이 컴포넌트가 마우스를 받고(`Modeler.Guest`), 화면은 옮기거나 확대할 수만 있습니다. 카메라를 다른 곳으로 옮기면 저절로 끝납니다. 막대에 맞는 카메라가 없으면 `Fits`가 False이고 마지막으로 맞았던 자리에 머뭅니다. 마우스 없이는 `Scene3D.Sketch.Match`의 `TurnToBars`와 `MeasureView`로 막대, 원점, 아는 길이에서 자리를 찾아 `New`나 `SetView`에 넣습니다.
- 그리드는 `Grid`(방 안, 위에서 본 집, 밖에서 본 집), `Planes`, `Spacing`, `GridUse`로 정합니다. `ShowModel`을 끄면 사진만 보입니다. 안내는 `Modeler.ToolHint`에 나옵니다.
- `ProjectPhoto(Overwrites, Trims)`는 고른 것에, 고른 것이 없으면 전체에 사진을 재질로 입힙니다. 재질이 있는 면을 덮어쓸지 묻고 싶으면 먼저 `CoversMaterials`를 봅니다. `Trims`를 켜면 다른 것에 가려진 면을 잘라 보이는 부분만 칠합니다. 그룹 안의 면은 자르지 않습니다.
- 사진의 한가운데가 카메라가 본 곳이라고 여깁니다. 그래서 한쪽을 잘라 낸 사진은 맞지 않습니다.
- 막대와 그리드는 장면의 `Match`에 있고 `.ask` 파일에 저장됩니다. 계산만 필요하면 `Scene3D.Sketch.Match`를 씁니다.

## 여러 모델 열기

`TSketchDocuments`를 폼에 놓고 `Modeler`에 `TSketchModeler`를 넣으면 컨트롤 하나에서 모델을 여러 개 열어 둡니다. 보이는 것은 하나이고, 나머지는 카메라와 실행 취소를 그대로 지닌 채 기다립니다. `TSketchDocumentTabs`는 그 모델들의 탭입니다.

```pascal
SketchDocumentTabs1.Documents := SketchDocuments1;
SketchDocuments1.Add;                              { 빈 모델을 열고 보여 줍니다 }
SketchModeler1.LoadFromFile('집.ask');
SketchDocuments1.Current.FileName := '집.ask';
SketchDocuments1.Current.MarkSaved;                { 지금이 파일과 같습니다 }
SketchDocuments1.Index := 0;                       { 첫 번째 모델로 돌아갑니다 }
```

- `Modeler.Editor`와 `Modeler.Model`은 언제나 보이는 모델의 것이라, 메뉴와 단추는 고칠 것이 없습니다. 다른 모델이 보이면 `OnShow`가, 이름이나 순서가 바뀌면 `OnChange`가 옵니다. 하던 동작은 그만두고, 맞추던 사진은 그 모델에 남기고 끝냅니다.
- `HasChanges`는 마지막 `MarkSaved` 뒤에 바뀌었는지를 모델마다 따로 압니다. `Tour`에 `TSketchTour`를 넣으면 고른 장면도 모델마다 기억합니다.
- `Close`는 묻지 않고 닫습니다. 마지막 하나를 닫으면 빈 모델이 남습니다. 복사한 것은 다른 모델에 붙여 넣을 수 있습니다.
- 탭은 끌어서 순서를 바꾸고, 저장하지 않은 모델에는 점이 붙습니다. 닫기 전에 물으려면 `OnClose`에서 묻고 `Documents.Close`를 부릅니다. 모델이 바뀔 때마다 `Follow`를 부르면 점과 이름이 따라갑니다.

## 자동 저장

`TSketchAutosave`는 저장하지 않은 모델의 사본을 만들어 둡니다. 프로그램이 갑자기 끝나면 다음에 켰을 때 그 사본을 엽니다. 사용자의 파일은 건드리지 않습니다.

```pascal
SketchAutosave1.Documents := SketchDocuments1;
SketchAutosave1.Folder := 설정폴더 + 'Recovery';
SketchAutosave1.Minutes := 5;
SketchAutosave1.Active := True;
for Left in SketchAutosave1.Leftovers do           { 갑자기 끝난 프로그램이 남긴 사본 }
  SketchAutosave1.Recover(Left);                   { 저장하지 않은 모델로 엽니다. 버리려면 Discard }
```

- 마지막 사본 뒤에 바뀐 모델만 쓰고, 저장하거나 닫은 모델의 사본은 지웁니다. 때가 되어도 그리는 중에는 기다리고, 손을 멈춘 틈에 씁니다. 바로 쓰려면 `SaveNow`를 부릅니다.
- 프로그램마다 폴더를 따로 쓰고 잠가 두므로, 같은 프로그램을 두 번 켜도 서로의 사본을 남은 것으로 보지 않습니다. 정상으로 끝날 때 `Finish`를 부르거나 컴포넌트를 없애면 사본이 모두 지워집니다.
- 사본을 쓰지 못하면 `OnError`가 오고 `Error`에 까닭이 있습니다.
- `KeepBackup(파일)`은 파일을 다시 쓰기 전에 지금 파일을 `이름~.ask`로 남깁니다.

## 보고서

`TSketchReport`는 모델에 무엇이 몇 개 있는지 표로 만듭니다.

```pascal
SketchReport1.Modeler := SketchModeler1;
Table := SketchReport1.Table;             { Titles와 Rows }
SketchReport1.SaveToFile('수량.csv');     { 스프레드시트에서 엽니다 }
```

- 열은 `Style.Columns`이고 이름, 태그, 재질, 부피, 자리, 길이, 단계, 경로 등에서 고릅니다. `Groups`를 켠 열의 값이 같은 것끼리 한 줄이 됩니다. 처음에는 컴포넌트마다 한 줄입니다.
- 한 줄에 값이 여럿이면 `Sum`이 정합니다. 서로 다른 값만, 값과 개수, 값마다 더한 것, 모두 더한 것입니다.
- `Levels`에 `1-3, 5`처럼 쓰면 그 깊이만 셉니다. 모델 자신이 1입니다. `OnlySelected`는 고른 것만 셉니다.
- 양식은 `ReportStyleToText`와 `TextToReportStyle`로 글로 바꿔 보관합니다.

## 아웃라이너

`TSketchOutline`은 모델에 있는 그룹과 컴포넌트를 모두 나무 모양으로 보여 줍니다. `Modeler`에 `TSketchModeler`를 넣고, 모델이 바뀌면 `UpdateOutline`을 부릅니다. 같은 모델이면 다시 만들지 않습니다.

- 줄을 누르면 어디에 있든 그것을 고르고, 들어 있는 그룹을 엽니다. Command를 누르면 하나씩 더하거나 빼고, Shift를 누르면 처음부터 거기까지 고릅니다. 함께 고를 수 있는 것은 같은 그룹 안에 있는 것뿐입니다.
- 오른쪽 눈은 숨기거나 보이게 하고, 두 번 누르거나 F2를 누르면 이름을 바꿉니다. 다른 줄로 끌면 그 안으로 들어가고, 목록 아래 빈 곳에 놓으면 모델로 나옵니다. 공간에서의 자리는 그대로입니다.
- `Search`에 넣은 말이 이름에 있는 것만 둘러싼 것과 함께 보여 줍니다.
- 그룹의 복사본 하나를 고치면 그 복사본만 달라지고, 컴포넌트를 고치면 같은 것이 모두 달라집니다. 잠긴 것과 그 안에 있는 것은 고치지 않습니다.

목록 없이는 `TSketchModel`에서 같은 일을 합니다. 자리는 번호의 줄로 적습니다. `[2, 0]`은 모델의 세 번째 그룹 안에 있는 첫 번째 것입니다.

```pascal
SketchModeler1.Editor.SelectPlaces([[2, 0]]);
SketchModeler1.Editor.MoveInto([[2, 0]], nil, Moved);   { 모델로 꺼냅니다 }
```

## 컴포넌트 목록

`TSketchPartList`는 컴포넌트를 작은 그림과 함께 보여 줍니다. 줄을 누르면 컴포넌트가 마우스에 매달리고, 화면을 누른 자리에 놓입니다.

- `Source`가 `psModel`이면 모델에 있는 컴포넌트를 쓰인 수, 모서리 수, 면 수와 함께 보여 주고, `psFolder`이면 `Folder`와 그 안의 폴더에 있는 파일을 보여 줍니다. 읽을 파일은 `Extensions`에 `.ask;.obj`처럼 적습니다. 이 패키지가 모르는 형식은 `OnReadFile`에서 읽습니다.
- `SelectChosen`은 같은 컴포넌트를 모두 고르고, `ReplaceChosen`은 고른 그룹과 컴포넌트를 모두 그것으로 바꿉니다. `SaveChosen`은 컴포넌트 하나를 파일로 저장합니다. 같은 파일을 두 번 넣어도 컴포넌트는 하나입니다.

## 모서리 부드럽게

`Editor.SoftenSelected`는 고른 것에서 두 면이 이루는 각이 `Angle`도 이하인 모서리를 부드럽게 하고, 나머지는 다시 보이게 합니다. 0이면 모두 보입니다. `Smooth`는 면도 둥글게 보이게 하고, `Flat`은 한 평면에 있는 면 사이의 모서리도 넣습니다. 고른 그룹과 컴포넌트는 그 안까지 바꿉니다. 슬라이더를 끄는 동안 이어서 불러도 실행 취소는 한 번입니다.

## 태그 목록

`TSketchTagList`를 폼에 놓고 `Modeler`에 `TSketchModeler`를 넣으면 태그가 폴더별로 보입니다. 모델이 바뀌면 `UpdateTags`를 부릅니다.

```pascal
procedure TForm1.SketchModeler1Change(Sender: TObject);
begin
  SketchTagList1.UpdateTags;
end;
```

- 체크로 태그와 폴더를 숨기고, 폴더 앞의 세모로 접고 폅니다. 태그나 폴더를 끌어다 폴더에 놓으면 그 안으로 들어갑니다.
- 태그 오른쪽의 네모는 태그의 색이고, 누르면 시스템의 색 창이 열립니다. `OnPickColor`로 다른 창을 쓸 수 있습니다.
- 고른 것은 `ChosenTag`와 `ChosenFolder`로 알 수 있습니다. 폴더는 `Model.AddTagFolder`, `ChangeTagFolder`, `RemoveTagFolder`로 고칩니다.
- 숨긴 폴더 안의 태그는 자신의 `Hidden`을 그대로 둡니다. 정말 숨었는지는 `Model.IsOff(Tag)`로 봅니다.

## 템플릿

`TSketchTemplates`를 폼에 놓고 `Modeler`에 `TSketchModeler`를 넣으면, 새 모델을 단위와 스타일, 시점이 정해진 채로 시작합니다. 건축, 평면도, 실내, 조경, 도시, 목공, 3D 프린팅에 맞춘 열두 가지가 들어 있습니다.

```pascal
SketchTemplates1.Folder := GetUserDir + 'Templates';   { 사용자가 만든 템플릿 }
SketchTemplates1.DefaultKey := 'building-mm';
SketchTemplates1.StartDefault;                         { 새 모델 }
SketchTemplates1.Save('우리 회사', '표제와 태그', '');   { 지금 모델을 템플릿으로 }
for I := 0 to SketchTemplates1.Count - 1 do
  ListBox1.Items.Add(SketchTemplates1[I].Name);
```

- 템플릿은 `.ask` 파일이고 모델에 있는 것이 모두 들어갑니다. 폴더에 `.ask` 파일을 넣어도 목록에 나옵니다. 이름과 설명은 `Model.About`에 있습니다.
- `Items[I].Key`는 바뀌지 않으므로, 기본 템플릿을 기억할 때 씁니다. 그 템플릿이 없어지면 첫 번째 것으로 시작합니다.
- `TakePicture`는 새 모델의 모습을 그립니다.

## 무늬와 여러 번 놓기

같은 면을 자리와 색을 바꾸어 여러 번 그릴 때는 `NewLook`으로 만든 `TSceneLook`을 씁니다. 그래픽 카드에는 한 번만 올라갑니다.

```pascal
Look := NewLook;
Look.Place.Origin := Vector3(3000, 0, 0);
Look.Texture := FBricks;
Painter.DrawMesh(FMesh, Look);
```

`Place`(`TPlace3`)는 옮기기, 돌리기, 크기, 거울을 모두 나타냅니다. 색, 뒷면의 색, 무늬 그림(`TSceneTexture`), 투명도, 흐리게도 여기에 정합니다. `Real`을 켜면 사진처럼 부드러운 빛을 받고, 해가 비춰도 색이 하얗게 날아가지 않습니다. `Metal`과 `Rough`(0에서 1)는 그때 금속처럼 보이는 정도와 거친 정도이고, 재질(`TSketchMaterial`)에도 같은 이름으로 있습니다. 모델에서는 `Style.Faces := fsReal`이 같은 일을 합니다. 무늬는 `AddCorner`로 만든 삼각형에 입혀집니다.

비치는 메시는 먼 삼각형부터 그려야 순서가 맞게 보입니다. `Pieces`는 메시를 평평한 조각으로 나누어 자리와 가운데를 알려 주고, `DrawMesh(Mesh, Look, Firsts, Counts)`는 고른 조각만 그 순서대로 그립니다.

## 그림자

`BeginShadows`부터 그 그림이 끝날 때까지는 카메라 대신 해가 면을 비춥니다. `True`가 돌아오면 그림자를 만드는 면을 `EndShadows`까지 모두 그려 주고, 그다음에 화면을 그립니다. 해, 상자, 버전이 그대로이면 `False`가 돌아오고 지난번 그림자를 다시 씁니다.

```pascal
Sun.Direction := Normalize3(Vector3(1, -1, 2));
Sun.Light := 0.8;
Sun.Dark := 0.45;
Sun.OnFaces := True;
if Painter.BeginShadows(Sun, Box, FVersion) then
begin
  Painter.DrawMesh(FMesh);
  Painter.EndShadows;
end;
Painter.DrawGroundShadows;
Painter.DrawMesh(FMesh);
```

모델 컨트롤에서는 `Model.Shadows`로 정합니다. `Shades`를 켜면 그림자를 켜지 않아도 해가 비추는 대로 면의 밝기가 달라집니다.

넓은 곳에서는 가까운 것의 그림자가 거칠어집니다. 그래서 보이는 곳을 거리에 따라 네 겹까지 나누어 따로 봅니다. `EndShadows` 다음에 `BeginNearShadows`가 `True`를 돌려주는 동안 같은 면을 다시 그리고 `EndShadows`를 불러 줍니다. 모델 컨트롤은 스스로 그렇게 합니다.

```pascal
while Painter.BeginNearShadows do
begin
  if Painter.CanCast(Middle, Radius) then Painter.DrawMesh(FMesh);
  Painter.EndShadows;
end;
```

`CanCast`는 그 자리의 공 안에 든 것이 지금 보는 겹에 그림자를 만들 수 있는지 알려 줍니다. 부르지 않고 모두 그려도 됩니다.

모델의 면과 그룹은 `Model.ShadeSelected(Casts, Receives)`로 그림자를 만들지, 받을지 정합니다. 바꾸지 않는 쪽은 `scKeep`입니다. 직접 그릴 때는 `Look.Receives`를 끄면 다른 것의 그림자가 지지 않습니다.

`DrawGroundShadows`는 Z가 0인 땅에 그림자를 그립니다. 위에서 볼 때 그림자는 땅 아래의 것을 가리고, `Hides`를 켜면 그림자가 없는 땅도 가립니다. 70%보다 투명한 면은 그림자를 만들지 않고, 조금이라도 비치는 면에는 다른 것의 그림자가 지지 않습니다.

## 마우스

| 조작 | 하는 일 |
| --- | --- |
| 가운데 단추로 끌기 | 돌리기 |
| Shift와 가운데 단추로 끌기 | 옮기기 |
| 휠, 트랙패드 두 손가락 | 마우스가 있는 곳을 향해 확대와 축소 |
| 왼쪽 단추로 끌기 | `Navigation`에 정한 일 |

| `Navigation` | 끌면 하는 일 |
| --- | --- |
| `snOrbit`, `snPan` | 돌리기(Shift = 옮기기, Alt = 화면까지 기울이기), 옮기기. 두 번 누르면 그 점이 가운데로 옵니다. |
| `snZoom` | 확대와 축소. Shift를 누르면 시야각을 바꿉니다. |
| `snWindow` | 상자로 두른 곳을 화면에 채우기 |
| `snStand` | 누른 곳에 서기. 누른 채 끌어서 놓은 곳을 바라봅니다. 그다음은 `snLook`으로 이어집니다. |
| `snLook` | 선 자리에서 둘러보기 |
| `snWalk` | 걷기. 멀리 끌수록 빠릅니다. 계단은 오르내리고 벽에서는 멈춥니다. Shift = 위아래와 옆으로, Option이나 Ctrl = 뛰기, Command = 벽 지나가기 |

- 눈높이는 `EyeHeight`이고 처음에는 1676.4mm(5'6")입니다. `TSketchModeler`에서는 걷는 동안 숫자로 칠 수 있습니다. 확대 도구에서는 `50deg`나 `35mm`로 시야각을 칩니다.
- `PreviousCamera`와 `NextCamera`는 앞서 보던 화면과 그다음 화면으로 갑니다. 프로그램이 `Camera`를 직접 바꿀 때는 먼저 `KeepCamera`를 부르세요.
- `AxesPlace`는 축을 그릴 자리입니다. `TSketchModeler`는 `Model.Axes`를 넣습니다.

## 유닛

| 유닛 | 내용 |
| --- | --- |
| `Scene3D.Geometry` | 벡터, 상자, 놓인 자리 `TPlace3`, 카메라 `TCamera3D`. 카메라는 수평을 지키고, `LookAt`에 위쪽 방향을 주거나 `Roll`로 돌리면 기울거나 뒤집힌 채로 봅니다. 그리지 않으므로 어디에서나 씁니다. Z축이 위쪽입니다. |
| `Scene3D.Order` | 비치는 면을 그리는 순서. 뒤에 있는 면이 먼저입니다. |
| `Scene3D.Exr` | `.exr` 그림을 읽습니다. DWA와 JPEG 2000으로 압축한 것, 여러 그림이 든 것은 읽지 않습니다. |
| `Scene3D.Light` | 빛이 담긴 `.hdr`과 `.exr` 그림을 읽고, 매끈하거나 거친 면이 그 빛을 어떻게 받는지 계산합니다. |
| `Scene3D.Painter` | 면 `TSceneMesh`와 그 무늬 `TSceneTexture`, 선 `TSceneLines`, 둥근 면의 윤곽선 `TSceneProfiles`, 바닥에 깐 도면처럼 평평한 그림 `TScenePicture`, 평면에 놓인 글자 `TSceneText`를 그리는 `TScenePainter`. OpenGL은 이 유닛에만 있습니다. |
| `Scene3D.View` | 폼에 놓는 컨트롤 `TSceneView` |
| `Scene3D.Walk` | 눈높이를 지키며 걷는 카메라 `TWalker` |
| `Scene3D.Sketch.Modeler` | 폼에 놓는 컨트롤 `TSketchModeler` |
| `Scene3D.Sketch.Print` | 인쇄하는 컴포넌트 `TSketchPrinter` |
| `Scene3D.Sketch.Tour` | 장면 사이를 옮겨 다니고 차례로 보여 주는 컴포넌트 `TSketchTour` |
| `Scene3D.Sketch.Film`, `Scene3D.Sketch.FilmFiles` | 장면을 비디오로 저장하는 컴포넌트 `TSketchFilm`, 비디오 파일 쓰기 |
| `Scene3D.Sketch.PhotoMatch` | 사진에 모델을 맞추는 컴포넌트 `TSketchPhotoMatch` |
| `Scene3D.Sketch.Match`, `Scene3D.Sketch.Project` | 막대 네 개에서 카메라 찾기, 사진을 면에 투영하고 가려진 곳 자르기 |
| `Scene3D.Sketch.Report` | 모델의 구성을 표와 CSV 파일로 만드는 컴포넌트 `TSketchReport` |
| `Scene3D.Sketch.Templates` | 새 모델의 처음 설정을 고르고 저장하는 컴포넌트 `TSketchTemplates` |
| `Scene3D.Sketch.Documents`, `Scene3D.Sketch.DocumentTabs` | 여러 모델을 열어 두는 컴포넌트 `TSketchDocuments`와 그 탭 `TSketchDocumentTabs` |
| `Scene3D.Sketch.Autosave` | 저장하지 않은 모델의 사본을 남기는 컴포넌트 `TSketchAutosave` |
| `Scene3D.Sketch.Outline` | 그룹과 컴포넌트의 나무 `TSketchOutline` |
| `Scene3D.Sketch.PartList` | 그림이 있는 컴포넌트 목록 `TSketchPartList`, 컴포넌트를 파일로 저장하기 |
| `Scene3D.Sketch.HatchList` | 단면 해치의 목록 `TSketchHatchList` |
| `Scene3D.Sketch.TagList` | 태그와 태그 폴더의 목록 `TSketchTagList` |
| `Scene3D.Sketch.Editor` | 그리기 도구. 마우스와 키보드로 모델을 고칩니다. |
| `Scene3D.Sketch.Model` | 점, 모서리, 면, 그룹, 재질, 태그, 장면, 실행 취소. 밀기/끌기와 따라가기의 계산도 여기에 있습니다. 그리지 않습니다. |
| `Scene3D.Sketch.Grip` | 원과 다각형의 반지름, 호의 끝과 높이를 한 점으로 바꾸기 |
| `Scene3D.Sketch.Along` | 컴포넌트를 경로에 늘어놓기 |
| `Scene3D.Sketch.Path`, `Scene3D.Sketch.Snap` | 따라갈 경로 찾기, 끝점과 중간점과 축에 달라붙기 |
| `Scene3D.Sketch.Solid` | 닫힌 입체인지 알아보기, 부피, 두 입체를 합치고 빼고 나누기 |
| `Scene3D.Sketch.Section`, `Scene3D.Sketch.Cut` | 단면 평면의 자리, 잘린 선과 채울 곳 계산 |
| `Scene3D.Sketch.Hatch`, `Scene3D.Sketch.HatchFiles` | 해치의 선 계산, 기본 해치, 해치 파일 읽기, 견본 그리기 |
| `Scene3D.Sketch.Letters`, `Scene3D.Sketch.Outlines` | 입체 글자, 글꼴에서 글자의 윤곽선 얻기 |
| `Scene3D.Sketch.Strokes` | 연필, 펜, 크레용, 마커로 그은 듯한 획 |
| `Scene3D.Sketch.Terrain`, `Scene3D.Sketch.Tin`, `Scene3D.Sketch.Ground` | 지형 만들기와 고치기, 점과 선 사이를 삼각형으로 채우기, 마우스 아래의 지형 찾기 |
| `Scene3D.Sketch.Fold` | 모서리를 옮겨 평평하지 않게 된 면을 SketchUp과 같은 자리에서 접기 |
| `Scene3D.Sketch.Meet` | 면이 서로 지나는 곳에 모서리 그리기 |
| `Scene3D.Sketch.Import`, `Scene3D.Sketch.Export` | 다른 프로그램의 3D 파일 읽기와 쓰기 |
| `Scene3D.Sketch.Mesh`, `Scene3D.Sketch.MeshBuild`, `Scene3D.Sketch.Normals` | 모델을 삼각형으로, 삼각형을 면과 모서리로 바꾸기, 둥근 면의 빛 |
| `Scene3D.Sketch.Plot`, `Scene3D.Sketch.PlotFiles` | 가려진 선을 지운 도면 계산, PDF와 SVG와 DXF로 쓰기 |
| `Scene3D.Sketch.Look`, `Scene3D.Sketch.Notes`, `Scene3D.Sketch.Units` | 스타일과 그림자와 카메라, 안내선과 치수, 길이를 읽고 쓰기 |
| `Scene3D.Sketch.Show`, `Scene3D.Sketch.NoteShow`, `Scene3D.Sketch.SectionShow`, `Scene3D.Sketch.Text`, `Scene3D.Sketch.Person` | 모델, 안내선과 치수, 단면 평면, 도면의 글자, 사람을 그리기 |
| `Scene3D.Sketch.Storage` | `.ask` 파일. 형식은 유닛의 맨 위에 있습니다. |
| `Scene3D.Sketch.Drawing`, `Scene3D.Sketch.Dxf`, `Scene3D.Sketch.Images` | 바닥에 까는 2D 도면, DXF와 그림 파일 읽기 |

## 시험

Free Pascal 3.2.4와 아띠 스튜디오의 소스가 필요합니다. 옆 폴더에 없으면 `ARTI_STUDIO`에 위치를 적습니다. 화면 없이 되고, 리눅스에 OSMesa(`libosmesa6`)가 있으면 그린 그림도 확인합니다.

```sh
tests/run.sh
```

`tests/sketchup`은 면과 모서리가 SketchUp과 같게 되는지 견주는 도구입니다. `cases.txt`에 적힌 순서를 `shapes.rb`가 SketchUp에서, `ShapeCases`가 이 패키지로 해 보고, `compare.py`가 다른 점을 보여 줍니다. `folds.jsonl`의 면들은 `folds.rb`로 SketchUp에서 접어 보고 어디에서 접히는지 잽니다. `axes.rb`와 `hands.rb`는 손으로만 쓸 수 있는 도구의 결과를 적고, `steps.inc`는 SketchUp에서 손으로 한 순서 가운데 결과가 같은 것으로, `ModelerTests`가 같은 결과가 나오는지 봅니다.

## 정보

Copyright 2026 ARTGRAMMER. MIT 라이선스입니다. 자세한 내용은 [LICENSE](LICENSE)에 있습니다.
