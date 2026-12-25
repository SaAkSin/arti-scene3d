# 아띠 Scene3D
> 3D 장면을 그리고 마우스로 돌려 보는 아띠 스튜디오 컴포넌트

폼에 `TSceneView`를 놓으면 하늘과 땅, 세 축이 있는 3D 화면이 나옵니다. 사용자는 마우스로 화면을 돌리고 옮기고 확대하며, 프로그램은 그 안에 면과 선을 그립니다. OpenGL 3.2를 쓰지만 프로그램이 OpenGL을 직접 부를 일은 없습니다.

## 설치

아띠 스튜디오의 **Component > Install Packages...**에서 `saaksin/arti-scene3d`를 설치합니다. 팔레트에 **3D** 쪽이 생깁니다. VCL에 `wkScene`이 있는 아띠 스튜디오가 필요합니다.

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

`TSceneMesh`, `TSceneLines`, `TSceneProfiles`, `TScenePicture`, `TSceneTexture`, `TSceneText`는 바뀔 때만 그래픽 카드로 보내므로, 그릴 때마다 만들지 말고 만들어 둔 것을 다시 쓰세요. 다 쓰면 `Free`로 없앱니다.

## 무늬와 여러 번 놓기

같은 면을 자리와 색을 바꾸어 여러 번 그릴 때는 `NewLook`으로 만든 `TSceneLook`을 씁니다. 그래픽 카드에는 한 번만 올라갑니다.

```pascal
Look := NewLook;
Look.Place.Origin := Vector3(3000, 0, 0);
Look.Texture := FBricks;
Painter.DrawMesh(FMesh, Look);
```

`Place`(`TPlace3`)는 옮기기, 돌리기, 크기, 거울을 모두 나타냅니다. 색, 뒷면의 색, 무늬 그림(`TSceneTexture`), 투명도, 흐리게도 여기에 정합니다. 무늬는 `AddCorner`로 만든 삼각형에 입혀집니다.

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

`DrawGroundShadows`는 Z가 0인 땅에 그림자를 그립니다. 70%보다 투명한 면은 그림자를 만들지 않습니다.

## 마우스

| 조작 | 하는 일 |
| --- | --- |
| 가운데 단추로 끌기 | 돌리기 |
| Shift와 가운데 단추로 끌기 | 옮기기 |
| 휠, 트랙패드 두 손가락 | 마우스가 있는 곳을 향해 확대와 축소 |
| 왼쪽 단추로 끌기 | `Navigation`에 정한 일(돌리기, 옮기기, 확대) |

## 유닛

| 유닛 | 내용 |
| --- | --- |
| `Scene3D.Geometry` | 벡터, 상자, 놓인 자리 `TPlace3`, 카메라 `TCamera3D`. 그리지 않으므로 어디에서나 씁니다. Z축이 위쪽입니다. |
| `Scene3D.Painter` | 면 `TSceneMesh`와 그 무늬 `TSceneTexture`, 선 `TSceneLines`, 둥근 면의 윤곽선 `TSceneProfiles`, 바닥에 깐 도면처럼 평평한 그림 `TScenePicture`, 평면에 놓인 글자 `TSceneText`를 그리는 `TScenePainter`. OpenGL은 이 유닛에만 있습니다. |
| `Scene3D.View` | 폼에 놓는 컨트롤 `TSceneView` |

## 시험

Free Pascal 3.2.4와 아띠 스튜디오의 소스가 필요합니다. 옆 폴더에 없으면 `ARTI_STUDIO`에 위치를 적습니다. 화면 없이 되고, 리눅스에 OSMesa(`libosmesa6`)가 있으면 그린 그림도 확인합니다.

```sh
tests/run.sh
```

## 정보

Copyright 2026 ARTGRAMMER. MIT 라이선스입니다. 자세한 내용은 [LICENSE](LICENSE)에 있습니다.
