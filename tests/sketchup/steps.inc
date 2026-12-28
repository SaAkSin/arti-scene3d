{ What a hand did in SketchUp 2027, seen from (3600, -3400, 2900) to (1000, 500, 250), and
  where the same came out here. "is" has the edges, the faces, the length of all edges in mm
  and the area of all faces in thousands of square mm. "px" is a place in the window, in the
  scale of the pictures that it was read from. }
const
  Steps: array[0..173] of string = (
    'rect: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; is 4 1 6000 2000',
    'rect-inside: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stRectangle; at 400 300 0; at 900 700 0; type 800,400; is 8 2 8400 2000',
    'rect-overlap: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stRectangle; at 1500 500 0; at 2400 1500 0; type 1000,1000; is 12 3 10000 2751',
    'rect-beside: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stRectangle; at 2000 0 0; at 2600 700 0; type 1000,1000; is 7 2 9000 3000',
    'rect-on-edge: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stRectangle; at 500 0 0; at 900 500 0; type 600,400; is 9 2 7400 2000',
    'line-splits: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stLine; at ' +
    '1000 0 0; at 1000 1000 0; key escape; is 7 2 7000 2000',
    'line-halfway: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stLine; at ' +
    '1000 0 0; at 1000 500 0; key escape; is 6 1 6500 2000',
    'line-crosses: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stLine; at ' +
    '1000 -500 0; at 1000 1500 0; key escape; is 9 2 7997 2000',
    'line-typed: tool stLine; at 0 0 0; at 800 0 0; type 1500; at 1500 700 0; type 900; at 0 ' +
    '0 0; is 3 1 4149 675',
    'triangle-3d: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stLine; at 0 0 800; at 1000 500 800; at ' +
    '2000 0 800; key escape; is 14 7 17434 8800',
    'box-again: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stPushPull; at 1000 500 800; at 1000 500 ' +
    '1000; type 400; is 12 6 16800 11200',
    'box-side: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; at ' +
    '1000 500 0; at 1000 500 300; type 800; tool stPushPull; at 1000 0 400; at 1000 -300 ' +
    '400; type 500; is 12 6 17200 11600',
    'box-lower: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stPushPull; at 1000 500 800; at 1000 500 ' +
    '1000; type -300; is 12 6 14000 7000',
    'box-flat: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; at ' +
    '1000 500 0; at 1000 500 300; type 800; tool stPushPull; at 1000 500 800; at 1000 500 ' +
    '1000; type -800; is 0 0 0 0',
    'box-boss: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; at ' +
    '1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 400 300 800; at 900 700 ' +
    '800; type 800,400; tool stPushPull; at 800 500 800; at 800 500 1000; type 300; is 24 11 ' +
    '21200 9520',
    'box-recess: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 400 300 800; at 900 700 ' +
    '800; type 800,400; tool stPushPull; at 800 500 800; at 800 500 1000; type -300; is 24 ' +
    '11 21200 9520',
    'box-through: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 400 300 800; at 900 700 ' +
    '800; type 800,400; tool stPushPull; at 800 500 800; at 800 500 1000; type -800; is 24 ' +
    '10 23200 10080',
    'box-beyond: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 400 300 800; at 900 700 ' +
    '800; type 800,400; tool stPushPull; at 800 500 800; at 800 500 1000; type -1200; is 24 ' +
    '11 24800 11680',
    'box-step: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; at ' +
    '1000 500 0; at 1000 500 300; type 800; tool stLine; at 1000 0 800; at 1000 1000 800; ' +
    'key escape; tool stPushPull; at 500 500 800; at 500 500 1000; type -300; is 18 8 17200 ' +
    '8200',
    'box-step-gone: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stPushPull; at 1000 500 0; at 1000 500 300; type 800; tool stLine; at 1000 0 800; at ' +
    '1000 1000 800; key escape; tool stPushPull; at 500 500 800; at 500 500 1000; type -800; ' +
    'is 12 6 11200 5200',
    'push-level: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stLine; at 1000 0 800; at 1000 1000 800; ' +
    'key escape; tool stPushPull; at 500 500 800; at 500 500 1000; type 200; at 1500 500 ' +
    '800; at 1500 500 900; type 200; is 15 7 17000 10000',
    'circle-sides: tool stCircle; type 12s; at 500 500 0; at 900 500 0; type 400; is 12 1 ' +
    '2485 480',
    'circle-cut: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stCircle; at ' +
    '1000 0 0; at 1300 0 0; type 300; is 18 3 7863 2135',
    'polygon-prism: tool stPolygon; at 500 500 0; at 900 500 0; type 400; tool stPushPull; ' +
    'at 500 500 0; at 500 500 300; type 600; is 18 8 8400 2271',
    'arc: tool stArc; at 0 0 0; at 1000 0 0; at 500 -300 0; type 300; is 12 0 1224 0',
    'arc-on-face: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stArc; at ' +
    '500 0 0; at 1500 0 0; at 1000 300 0; type 300; is 18 2 7223 2000',
    'roof: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; at ' +
    '1000 500 0; at 1000 500 300; type 800; tool stLine; at 0 500 800; at 2000 500 800; key ' +
    'escape; tool stMove; at 1000 500 800; at 1000 500 1200; type 400; is 15 7 17761 9761',
    'move-corner: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stMove; at 2000 0 800; at 2000 0 1200; ' +
    'type 300; is 13 7 17823 9305',
    'move-face: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stSelect; at 1000 500 800; tool stMove; ' +
    'at 1000 500 800; at 1400 500 800; type 300; is 12 6 15418 8909',
    'move-edge: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stMove; at 1000 0 800; at 1000 -400 800; ' +
    'type 300; is 12 6 15909 9749',
    'move-far: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stSelect; key ' +
    'all; tool stMove; at 0 0 0; at 0 -700 0; type 500; is 4 1 6000 2000',
    'rotate-face: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stSelect; ' +
    'key all; tool stRotate; at 0 0 0; at 1000 0 0; at 900 500 0; type 30; is 4 1 6000 2000',
    'scale: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stSelect; key ' +
    'all; tool stScale; at 2000 1000 0; at 2400 1200 0; type 1.5; is 4 1 9000 4500',
    'offset-in: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stOffset; at ' +
    '1000 60 0; at 1000 200 0; type 150; is 8 2 10800 2000',
    'offset-out: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stOffset; at ' +
    '1000 60 0; at 1000 -300 0; type 150; is 8 2 13200 2990',
    'offset-circle: tool stCircle; at 500 500 0; at 900 500 0; type 400; tool stOffset; at ' +
    '900 500 0; at 700 500 0; type 100; is 24 2 4348 480',
    'erase-edge: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stErase; at 1000 0 800; is 11 4 13200 ' +
    '5200',
    'erase-divider: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stLine; ' +
    'at 1000 0 0; at 1000 1000 0; key escape; tool stErase; at 1000 500 0; is 4 1 6000 2000',
    'erase-inner: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stRectangle; at 400 300 0; at 900 700 0; type 800,400; tool stSelect; at 800 500 0; key ' +
    'delete; is 8 1 8400 1680',
    'delete-face: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stSelect; at 1000 500 800; key delete; ' +
    'is 12 5 15200 6800',
    'heal: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; at ' +
    '1000 500 0; at 1000 500 300; type 800; tool stSelect; at 1000 500 800; key delete; tool ' +
    'stLine; at 0 0 800; at 2000 0 800; key escape; is 12 6 15200 8800',
    'tape-line: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stTape; at ' +
    '1000 0 0; at 1000 400 0; type 300; is 4 1 6000 2000',
    'protractor: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stProtractor; at 0 0 0; at 1000 0 0; at 900 500 0; type 30; is 4 1 6000 2000',
    'group-box: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stSelect; key all; key group; tool ' +
    'stMove; at 0 0 0; at 0 -700 0; type 500; is 12 6 15200 8800',
    'group-stays: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stSelect; ' +
    'key all; key group; tool stLine; at 1000 0 0; at 1000 1000 0; key escape; is 5 1 7000 ' +
    '2000',
    'offset-polygon: tool stPolygon; at 500 500 0; at 900 500 0; type 400; tool stOffset; at ' +
    '850 500 0; at 700 500 0; type 100; is 12 2 4107 416',
    'offset-arc: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stArc; at ' +
    '500 0 0; at 1500 0 0; at 1000 300 0; type 300; tool stOffset; at 1000 250 0; at 1000 ' +
    '150 0; type 100; is 27 3 8410 2000',
    'box-under: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stPushPull; at 1000 500 800; at 1000 500 ' +
    '1000; type -1200; is 12 6 13600 6400',
    'boss-back: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 400 300 800; at 900 700 ' +
    '800; type 800,400; tool stPushPull; at 800 500 800; at 800 500 1000; type 300; at 800 ' +
    '500 1100; at 800 500 1300; type -300; is 16 7 17600 8800',
    'roof-push: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stLine; at 0 500 800; at 2000 500 800; ' +
    'key escape; tool stMove; at 1000 500 800; at 1000 500 1200; type 400; tool stPushPull; ' +
    'at 1000 250 1000; at 1000 50 1250; type 200; is 21 9 22561 10817',
    'top-up: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; at ' +
    '1000 500 0; at 1000 500 300; type 800; tool stSelect; at 1000 500 800; tool stMove; at ' +
    '1000 500 800; at 1000 500 1100; type 200; is 12 6 16000 10000',
    'wall-circle: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stCircle; at 1000 0 400; at 1200 0 400; ' +
    'type 200; tool stPushPull; at 1000 0 400; at 1000 -200 400; type -1000; is 48 18 29685 ' +
    '9802',
    'corner-cut: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 2000 0 800; at 1500 400 ' +
    '800; type 500,400; tool stPushPull; at 1750 200 800; at 1750 200 1000; type -300; is 21 ' +
    '9 17600 8800',
    'move-mid-edge: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stPushPull; at 1000 500 0; at 1000 500 300; type 800; tool stLine; at 1000 0 800; at ' +
    '1000 1000 800; key escape; tool stMove; at 1000 500 800; at 1400 500 800; type 300; is ' +
    '15 7 16200 8800',
    'rect-low-corner: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stMove; ' +
    'at 2000 0 0; at 2500 0 0; type 400; is 4 1 6477 2200',
    'frustum: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; at ' +
    '1000 500 0; at 1000 500 300; type 800; tool stSelect; at 1000 500 800; tool stScale; at ' +
    '2000 1000 800; at 1700 850 800; type 0.5; is 12 6 13399 6676',
    'push-slant: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stMove; at 1000 0 800; at 1000 -400 800; ' +
    'type 300; tool stPushPull; at 1000 -150 400; at 1000 -450 500; type 200; is 18 8 20709 ' +
    '10891',
    'push-round-side: tool stCircle; at 500 500 0; at 900 500 0; type 400; tool stPushPull; ' +
    'at 500 500 0; at 500 500 300; type 600; at 700 160 300; at 800 -40 300; type 200; is 36 ' +
    '14 7369 1457',
    'erase-upright: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stPushPull; at 1000 500 0; at 1000 500 300; type 800; tool stErase; at 2000 0 400; is ' +
    '11 4 14400 6400',
    'two-lines: tool stLine; at 0 0 0; at 1000 0 0; at 1800 0 0; key escape; is 2 0 1799 0',
    'line-over-edge: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stLine; ' +
    'at 500 0 0; at 1500 0 0; key escape; is 6 1 6000 2000',
    'line-longer: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stLine; at ' +
    '1000 0 0; at 2800 0 0; key escape; is 6 1 6800 2000',
    'circle-across: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stLine; ' +
    'at 1000 0 0; at 1000 1000 0; key escape; tool stCircle; at 1000 500 0; at 1300 500 0; ' +
    'type 300; is 21 4 8863 2000',
    'inner-up: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stRectangle; ' +
    'at 400 300 0; at 900 700 0; type 800,400; tool stPushPull; at 800 500 0; at 800 500 ' +
    '200; type 300; is 16 6 12000 2720',
    'frame-up: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stRectangle; ' +
    'at 400 300 0; at 900 700 0; type 800,400; tool stPushPull; at 1700 500 0; at 1700 500 ' +
    '200; type 300; is 24 11 19200 6200',
    'tray: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; at ' +
    '1000 500 0; at 1000 500 300; type 800; tool stOffset; at 1000 60 800; at 1000 200 800; ' +
    'type 100; tool stPushPull; at 1000 500 800; at 1000 500 1000; type -700; is 24 11 28400 ' +
    '12440',
    'top-down: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; at ' +
    '1000 500 0; at 1000 500 300; type 800; tool stSelect; at 1000 500 800; tool stMove; at ' +
    '1000 500 800; at 1000 500 500; type 1000; is 12 6 12800 5200',
    'side-half: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stLine; at 1000 0 800; at 1000 0 0; key ' +
    'escape; tool stPushPull; at 1500 0 400; at 1500 -300 400; type 400; is 18 8 18400 10240',
    'side-half-in: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stPushPull; at 1000 500 0; at 1000 500 300; type 800; tool stLine; at 1000 0 800; at ' +
    '1000 0 0; key escape; tool stPushPull; at 1500 0 400; at 1500 -300 400; type -400; is ' +
    '18 8 16800 8000',
    'cut-half: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; at ' +
    '1000 500 0; at 1000 500 300; type 800; tool stLine; at 1000 0 800; at 1000 0 0; key ' +
    'escape; tool stPushPull; at 1500 0 400; at 1500 -300 400; type -1000; is 12 6 11200 5200',
    'two-boxes: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 2000 0 0; at 2500 400 0; ' +
    'type 600,400; tool stPushPull; at 2300 200 0; at 2300 200 300; type 500; is 24 12 20300 ' +
    '10080',
    'push-to-wall: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stPushPull; at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 2600 0 0; at ' +
    '3000 700 0; type 600,1000; tool stPushPull; at 2900 500 0; at 2900 500 300; type 800; ' +
    'at 2600 300 500; at 2400 300 500; type 600; is 24 12 27200 14240',
    'ridge-line: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stLine; at 0 500 800; at 2000 500 800; ' +
    'key escape; tool stMove; at 1000 500 800; at 1000 500 1200; type 400; tool stMove; at ' +
    '2000 500 1200; at 2000 500 1500; type 200; is 17 9 22347 10147',
    'rect-corner-ground: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stRectangle; at 2000 1000 0; at 1500 600 0; type 500,400; tool stPushPull; at 1750 800 ' +
    '0; at 1750 800 300; type 300; is 16 6 9900 2540',
    'erase-merge: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stRectangle; at 2000 0 0; at 2600 700 0; type 1000,1000; tool stErase; at 2000 500 0; ' +
    'is 4 1 8000 3000',
    'half-up: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stLine; at 1000 ' +
    '0 0; at 1000 1000 0; key escape; tool stPushPull; at 1500 500 0; at 1500 500 300; type ' +
    '300; is 15 6 12200 3200',
    'half-down: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stLine; at ' +
    '1000 0 0; at 1000 1000 0; key escape; tool stPushPull; at 1500 500 0; at 1500 500 300; ' +
    'type -300; is 15 6 12200 3200',
    'corner-down: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stRectangle; at 2000 1000 0; at 1500 600 0; type 500,400; tool stPushPull; at 1750 800 ' +
    '0; at 1750 800 300; type -300; is 16 6 9900 2540',
    'beside-down: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 2000 0 0; at 2500 400 0; ' +
    'type 600,400; tool stPushPull; at 2300 200 0; at 2300 200 300; type -300; is 24 12 ' +
    '20000 9880',
    'beside-tall: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 2000 0 0; at 2500 400 0; ' +
    'type 600,400; tool stPushPull; at 2300 200 0; at 2300 200 300; type 1100; is 26 13 ' +
    '22400 11160',
    'corner-up: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 2000 0 800; at 1500 400 ' +
    '800; type 500,400; tool stPushPull; at 1750 200 800; at 1750 200 1000; type 300; is 21 ' +
    '9 18200 9340',
    'slant-back-out: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stPushPull; at 1000 500 0; at 1000 500 300; type 800; tool stMove; at 1000 0 800; at ' +
    '1000 400 800; type 300; tool stPushPull; at 1000 150 400; at 1000 -150 500; type 100; ' +
    'is 18 8 19109 8640',
    'line-onto: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stLine; at ' +
    '2400 200 0; at 2400 1400 0; key escape; tool stMove; at 2400 800 0; at 2000 800 0; type ' +
    '1000; is 7 1 7202 2000',
    'line-turned: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stLine; at ' +
    '2400 500 0; at 3600 500 0; key escape; tool stRotate; at 2400 500 0; at 2900 500 0; at ' +
    '2400 900 0; type 170; is 7 1 7200 2000',
    'box-onto: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; at ' +
    '1000 500 0; at 1000 500 300; type 800; tool stSelect; key all; tool stMove; at 1000 0 ' +
    '0; at 1000 -400 0; type 500; is 12 6 15200 8800',
    'two-circles: tool stCircle; at 500 500 0; at 900 500 0; type 400; tool stCircle; at ' +
    '1000 500 0; at 1400 500 0; type 400; is 28 3 4969 843',
    'circle-corner: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stCircle; ' +
    'at 2000 0 0; at 2300 0 0; type 300; is 18 3 7863 2202',
    'round-corner: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stPushPull; at 1000 500 0; at 1000 500 300; type 800; tool stArc; at 1600 0 800; at ' +
    '2000 400 800; at 1900 100 800; type 120; tool stPushPull; at 1980 20 800; at 1980 20 ' +
    '1000; type -800; is 48 18 24464 8600',
    'hole-through: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stPushPull; at 1000 500 0; at 1000 500 300; type 800; tool stCircle; at 1000 500 800; ' +
    'at 1300 500 800; type 300; tool stPushPull; at 1000 500 800; at 1000 500 1000; type ' +
    '-800; is 48 18 28527 9751',
    'hole-edge: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 400 300 800; at 900 700 ' +
    '800; type 800,400; tool stPushPull; at 800 500 800; at 800 500 1000; type -800; tool ' +
    'stMove; at 800 700 800; at 800 850 800; type 200; is 24 10 23649 10100',
    'overlap-push: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stRectangle; at 1500 500 0; at 2400 1500 0; type 1000,1000; tool stPushPull; at 1750 ' +
    '750 0; at 1750 750 300; type 300; is 20 7 13197 3350',
    'step-again: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stLine; at 1000 0 800; at 1000 1000 800; ' +
    'key escape; tool stPushPull; at 500 500 800; at 500 500 1000; type -300; tool ' +
    'stPushPull; at 1500 500 800; at 1500 500 1000; type -300; is 15 7 15000 7000',
    'notch-fill: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 2000 0 800; at 1500 400 ' +
    '800; type 500,400; tool stPushPull; at 1750 200 800; at 1750 200 1000; type -300; tool ' +
    'stPushPull; at 1750 200 500; at 1750 200 700; type 300; is 16 7 16100 8800',
    'rect-turned: tool stRectangle; at 0 0 0; at 900 500 0; type 1000,1000; tool stRotate; ' +
    'at 0 0 0; at 800 0 0; at 700 300 0; type 45; is 4 1 4146 707',
    'polygon-snap: tool stPolygon; at 500 500 0; at 900 540 0; type 400; is 6 1 2400 416',
    'hex-corner: tool stPolygon; at 500 500 0; at 900 500 0; type 400; tool stPushPull; at ' +
    '500 500 0; at 500 500 300; type 500; tool stMove; at 900 500 500; at 900 500 900; type ' +
    '200; is 18 8 6831 1472',
    'ell-corner: tool stLine; at 0 0 0; at 2000 0 0; at 2000 600 0; at 1000 600 0; at 1000 ' +
    '1200 0; at 0 1200 0; at 0 0 0; tool stPushPull; at 500 500 0; at 500 500 300; type 500; ' +
    'tool stMove; at 2000 0 500; at 2000 0 900; type 200; is 21 11 20720 7189',
    'ell-inner: tool stLine; at 0 0 0; at 2000 0 0; at 2000 600 0; at 1000 600 0; at 1000 ' +
    '1200 0; at 0 1200 0; at 0 0 0; tool stPushPull; at 500 500 0; at 500 500 300; type 500; ' +
    'tool stMove; at 1000 600 500; at 1000 600 900; type 200; is 21 11 20739 7206',
    'ell-side: tool stLine; at 0 0 0; at 2000 0 0; at 2000 600 0; at 1000 600 0; at 1000 ' +
    '1200 0; at 0 1200 0; at 0 0 0; tool stPushPull; at 500 500 0; at 500 500 300; type 500; ' +
    'tool stMove; at 2000 300 500; at 2000 300 900; type 200; is 18 8 15467 6594',
    'tri-out: tool stLine; at 0 0 0; at 1500 0 0; at 750 1000 0; at 0 0 0; tool stPushPull; ' +
    'at 700 300 0; at 700 300 300; type 600; tool stPushPull; at 700 0 300; at 700 -300 300; ' +
    'type 200; is 15 7 11791 4733',
    'pair-raise: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 2000 0 0; at 2500 400 0; ' +
    'type 600,400; tool stPushPull; at 2300 200 0; at 2300 200 300; type 500; tool ' +
    'stPushPull; at 2300 200 500; at 2300 200 700; type 100; is 24 12 20600 10240',
    'pair-lower: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 2000 0 0; at 2500 400 0; ' +
    'type 600,400; tool stPushPull; at 2300 200 0; at 2300 200 300; type 500; tool ' +
    'stPushPull; at 2300 200 500; at 2300 200 700; type -200; is 24 12 19700 9760',
    'pair-wall: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 2000 0 0; at 2500 400 0; ' +
    'type 600,400; tool stPushPull; at 2300 200 0; at 2300 200 300; type 500; tool ' +
    'stPushPull; at 2000 700 600; at 2300 700 600; type 300; is 29 14 22100 10890',
    'pair-front: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 2000 0 0; at 2500 400 0; ' +
    'type 600,400; tool stPushPull; at 2300 200 0; at 2300 200 300; type 500; tool ' +
    'stPushPull; at 2300 0 250; at 2300 -200 250; type 200; is 27 13 21600 10520',
    'offset-hole2: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stRectangle; at 400 300 0; at 900 700 0; type 800,400; tool stOffset; at 1700 100 0; at ' +
    '1700 250 0; type 100; is 12 3 13600 2000',
    'ring-cup: tool stCircle; at 500 500 0; at 900 500 0; type 400; tool stPushPull; at 500 ' +
    '500 0; at 500 500 300; type 600; tool stOffset; at 850 500 600; at 700 500 600; type ' +
    '100; tool stPushPull; at 500 500 600; at 500 500 800; type -300; is 72 27 19496 3010',
    'move-inner: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stRectangle; ' +
    'at 400 300 0; at 900 700 0; type 500,400; tool stSelect; at 700 500 0; tool stMove; at ' +
    '700 500 0; at 1100 500 0; type 300; is 8 2 7800 2000',
    'move-inner-out: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stRectangle; at 400 300 0; at 900 700 0; type 500,400; tool stSelect; at 700 500 0; ' +
    'tool stMove; at 700 500 0; at 1100 500 0; type 1400; is 12 3 7800 2120',
    'circle-grow: tool stCircle; at 500 500 0; at 900 500 0; type 400; tool stMove; at 900 ' +
    '500 0; at 1100 500 0; type 200; is 12 1 3727 1080',
    'circle-shift: tool stCircle; at 500 500 0; at 900 500 0; type 400; tool stMove; at ' +
    '782.8 782.8 0; at 1100 782.8 0; type 300; is 12 1 2485 480',
    'poly-grow: tool stPolygon; at 500 500 0; at 900 500 0; type 400; tool stMove; at 900 ' +
    '500 0; at 1100 500 0; type 200; is 6 1 3600 935',
    'poly-edge: tool stPolygon; at 500 500 0; at 900 500 0; type 400; tool stMove; at 800 ' +
    '326.8 0; at 1000 326.8 0; type 200; is 6 1 2400 416',
    'arc-end: tool stArc; at 0 0 0; at 1000 0 0; at 500 300 0; tool stMove; at 1000 0 0; at ' +
    '1300 0 0; type 200; is 12 0 1467 0',
    'arc-mid: tool stArc; at 0 0 0; at 1000 0 0; at 500 300 0; tool stMove; at 500 300 0; at ' +
    '500 500 0; type 200; is 12 0 1565 0',
    'rect-corner-up: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stMove; ' +
    'at 2000 0 0; at 2000 0 400; type 300; is 4 1 5631 1665',
    'rect-edge-up: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stMove; at ' +
    '2000 500 0; at 2000 500 400; type 300; is 4 1 6045 2022',
    'box-corner-x: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stPushPull; at 1000 500 0; at 1000 500 300; type 800; tool stMove; at 2000 0 800; at ' +
    '2400 0 800; type 300; is 13 7 16914 9115',
    'box-edge-aslant: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stPushPull; at 1000 500 0; at 1000 500 300; type 800; tool stMove; at 1000 0 800; at ' +
    '1300 -500 800; type 300; is 12 6 14986 8408',
    'half-corner-up: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stPushPull; at 1000 500 0; at 1000 500 300; type 800; tool stLine; at 1000 0 800; at ' +
    '1000 1000 800; key escape; tool stMove; at 1000 0 800; at 1000 0 1200; type 300; is 15 ' +
    '7 16244 8800',
    'hole-circle: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stCircle; ' +
    'at 700 500 0; at 1000 500 0; type 300; tool stSelect; at 700 400 0; tool stMove; at 700 ' +
    '500 0; at 1100 500 0; type 400; is 16 2 7863 2000',
    'roof-down: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stLine; at 0 500 800; at 2000 500 800; ' +
    'key escape; tool stMove; at 1000 500 800; at 1000 800 800; type 200; is 15 7 17200 8800',
    'ell-side-out: tool stLine; at 0 0 0; at 2000 0 0; at 2000 600 0; at 1000 600 0; at 1000 ' +
    '1200 0; at 0 1200 0; at 0 0 0; tool stPushPull; at 500 500 0; at 500 500 300; type 500; ' +
    'tool stMove; at 2000 300 500; at 2400 300 500; type 200; is 18 8 16267 7034',
    'ell-notch: tool stLine; at 0 0 0; at 2000 0 0; at 2000 600 0; at 1000 600 0; at 1000 ' +
    '1200 0; at 0 1200 0; at 0 0 0; tool stPushPull; at 500 500 0; at 500 500 300; type 500; ' +
    'tool stMove; at 1500 600 500; at 1500 900 500; type 200; is 18 8 15867 7030',
    'cyl-front: tool stCircle; at 500 500 0; at 900 500 0; type 400; tool stPushPull; at 500 ' +
    '500 0; at 500 500 300; type 600; tool stMove; at 500 100 600; at 500 -100 600; type ' +
    '200; is 36 14 13801 3518',
    'cyl-side: tool stCircle; at 500 500 0; at 900 500 0; type 400; tool stPushPull; at 500 ' +
    '500 0; at 500 500 300; type 600; tool stMove; at 500 100 300; at 500 -100 300; type ' +
    '200; is 36 14 14654 4396',
    'circle-low: tool stCircle; at 500 500 0; at 900 500 0; type 400; tool stMove; at 500 ' +
    '100 0; at 500 -100 0; type 100; is 12 1 3106 750',
    'recess-over: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 400 300 800; at 900 700 ' +
    '800; type 800,400; tool stPushPull; at 800 500 800; at 800 500 1000; type -300; tool ' +
    'stPushPull; at 800 600 500; at 800 600 700; type 500; is 24 11 25200 13720',
    'step-over: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stLine; at 1000 0 800; at 1000 1000 800; ' +
    'key escape; tool stPushPull; at 1500 500 800; at 1500 500 1000; type -300; tool ' +
    'stPushPull; at 1500 500 500; at 1500 500 700; type 600; is 18 8 18400 10000',
    'arc-side: tool stArc; at 0 0 0; at 1000 0 0; at 500 300 0; tool stMove; at 243.3 260.4 ' +
    '0; at 243.3 460.4 0; type 200; is 12 0 1223 0',
    'cyl-a: tool stCircle; at 500 500 0; at 900 500 0; type 400; tool stPushPull; at 500 500 ' +
    '0; at 500 500 300; type 600; tool stMove; at 895 506 585; at 1095 506 585; type 200; is ' +
    '36 14 13801 3518',
    'cyl-b: tool stCircle; at 500 500 0; at 900 500 0; type 400; tool stPushPull; at 500 500 ' +
    '0; at 500 500 300; type 600; tool stMove; at 883 506 600; at 1083 506 600; type 200; is ' +
    '36 14 13801 3518',
    'cyl-c: tool stCircle; at 500 500 0; at 900 500 0; type 400; tool stPushPull; at 500 500 ' +
    '0; at 500 500 300; type 600; tool stMove; at 495 106 585; at 495 -94 585; type 200; is ' +
    '36 14 13801 3518',
    'cyl-d: tool stCircle; at 500 500 0; at 900 500 0; type 400; tool stPushPull; at 500 500 ' +
    '0; at 500 500 300; type 600; tool stMove; at 495 118 600; at 495 -82 600; type 200; is ' +
    '36 14 13801 3518',
    'pair-near: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stRectangle; at 2000 0 0; at 2500 400 0; ' +
    'type 600,400; tool stPushPull; at 2300 200 0; at 2300 200 300; type 500; tool ' +
    'stPushPull; at 2300 200 500; at 2300 200 700; type 250; is 24 12 21050 10480',
    'poly-two: tool stPolygon; at 500 500 0; at 900 500 0; type 400; tool stMove; at 500 ' +
    '153.6 0; at 500 0 0; type 200; is 6 1 3786 1034',
    'poly-corner: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stMove; at 700 153.6 0; at 900 153.6 0; type 200; is 6 1 2400 416',
    'hex-corner-out: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stMove; at 700 153.6 500; at ' +
    '900 153.6 500; type 200; is 18 8 6600 1551',
    'hex-corner-aslant: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stMove; at 700 153.6 500; at ' +
    '800 -19.6 500; type 200; is 18 8 6600 1551',
    'hex-corner-up: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stMove; at 700 153.6 500; at ' +
    '700 153.6 900; type 200; is 18 8 9000 2511',
    'hex-corner-main: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stMove; at 900 500 500; at ' +
    '1100 500 500; type 200; is 18 8 9231 2938',
    'hex-wall: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stMove; at 800 326.8 250; at ' +
    '1000 200 250; type 200; is 18 8 7800 2031',
    'hex-wall-aside: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stMove; at 860 430.7 250; at ' +
    '1060 330 250; type 200; is 18 8 7800 2031',
    'hex-side-main: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stMove; at 900 500 250; at ' +
    '1100 500 250; type 200; is 18 8 10200 3671',
    'hex-top: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stMove; at 500 500 500; at 900 ' +
    '300 500; type 200; is 18 8 6600 1551',
    'hex-top-edge: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stMove; at 800 326.8 500; at ' +
    '1000 200 500; type 200; is 18 8 6600 1551',
    'hex-low-corner: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stMove; at 700 153.6 0; at 900 ' +
    '153.6 0; type 200; is 18 8 9000 2511',
    'box-top-hover: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stPushPull; at 1000 500 0; at 1000 500 300; type 800; tool stMove; at 1000 500 800; at ' +
    '1400 500 800; type 300; is 12 6 15418 8909',
    'box-front-hover: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stPushPull; at 1000 500 0; at 1000 500 300; type 800; tool stMove; at 1000 0 400; at ' +
    '1200 -300 400; type 300; is 12 6 15376 8976',
    'flat-hover: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stMove; at ' +
    '1000 500 0; at 1400 700 0; type 300; is 4 1 6000 2000',
    'flat-hex-hover: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stMove; at 500 500 0; at 900 600 0; type 200; is 6 1 2400 416',
    'half-top-hover: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stPushPull; at 1000 500 0; at 1000 500 300; type 800; tool stLine; at 1000 0 800; at ' +
    '1000 1000 800; key escape; tool stMove; at 500 500 800; at 400 800 800; type 200; is 15 ' +
    '7 16281 9187',
    'inner-hover: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool ' +
    'stRectangle; at 400 300 0; at 900 700 0; type 500,400; tool stMove; at 700 500 0; at ' +
    '1000 550 0; type 200; is 8 2 7800 2000',
    'cyl-top-off: tool stCircle; type 24s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 600; tool stMove; at 782.8 217.2 600; at ' +
    '982.8 217.2 600; type 200; is 72 26 14612 1996',
    'cyl-top-hover: tool stCircle; type 24s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 600; tool stMove; at 500 500 600; at 900 ' +
    '300 600; type 200; is 72 26 14612 1996',
    'cone-top-hover: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stMove; at 900 500 500; at ' +
    '1100 500 500; type 200; tool stMove; at 500 500 500; at 900 300 500; type 200; is 18 8 ' +
    '9434 2988',
    'cone-wall: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stMove; at 900 500 500; at ' +
    '1100 500 500; type 200; tool stMove; at 900 260 250; at 1050 170 250; type 100; is 18 8 ' +
    '9231 2938',
    'pent-corner: tool stPolygon; type 5s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stMove; at 623.6 119.6 500; at ' +
    '823.6 119.6 500; type 200; is 15 7 6202 1466',
    'pent-wall: tool stPolygon; type 5s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stMove; at 761.8 309.8 250; at ' +
    '950 180 250; type 200; is 15 7 7202 1936',
    'obl-top: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stSelect; at 500 500 500; ' +
    'shift 300 0 0; tool stMove; px 549.7 383.3; px 594.0 419.8; type 200; is 18 8 7099 1687',
    'obl-corner: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stSelect; at 500 500 500; ' +
    'shift 300 0 0; tool stMove; px 542.0 420.9; px 576.9 432.3; type 200; is 18 8 9499 2579',
    'obl-wall: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stSelect; at 500 500 500; ' +
    'shift 300 0 0; tool stMove; px 554.9 448.3; px 573.8 470.7; type 200; is 18 8 8299 2133',
    'slab-top: tool stLine; at 1000 600 0; at 0 600 0; at 0 0 0; at 1000 0 0; key escape; ' +
    'tool stArc; at 1000 0 0; at 1000 600 0; at 1300 300 0; type 300; tool stPushPull; at ' +
    '700 300 0; at 700 300 300; type 500; tool stMove; px 478.7 383.3; px 530.7 411.6; type ' +
    '200; is 45 17 11571 2540',
    'slabl-right: tool stLine; at 300 0 0; at 1300 0 0; at 1300 600 0; at 300 600 0; key ' +
    'escape; tool stArc; at 300 600 0; at 300 0 0; at 0 300 0; type 300; tool stPushPull; at ' +
    '700 300 0; at 700 300 300; type 500; tool stMove; px 611.1 470.7; px 646.7 482.9; type ' +
    '100; is 45 17 14979 3462',
    'slab-arcwall: tool stLine; at 1000 600 0; at 0 600 0; at 0 0 0; at 1000 0 0; key ' +
    'escape; tool stArc; at 1000 0 0; at 1000 600 0; at 1300 300 0; type 300; tool ' +
    'stPushPull; at 700 300 0; at 700 300 300; type 500; tool stMove; px 571.4 484.7; px ' +
    '582.4 515.5; type 100; is 45 17 14863 3406',
    'slab-vert: tool stLine; at 1000 600 0; at 0 600 0; at 0 0 0; at 1000 0 0; key escape; ' +
    'tool stArc; at 1000 0 0; at 1000 600 0; at 1300 300 0; type 300; tool stPushPull; at ' +
    '700 300 0; at 700 300 300; type 500; tool stMove; px 524.2 479.8; px 515.8 505.3; type ' +
    '100; is 45 17 14953 3550',
    'hex-top-chosen: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stSelect; at 500 500 500; tool ' +
    'stMove; px 502.7 369.0; px 542.8 403.6; type 200; is 18 8 6600 1551',
    'boss-top: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; at ' +
    '1000 500 0; at 1000 500 300; type 800; tool stCircle; type 24s; at 1000 500 800; at ' +
    '1200 500 800; type 200; tool stPushPull; at 1000 500 800; at 1000 500 1000; type 300; ' +
    'tool stMove; px 582.4 279.8; px 625.5 299.9; type 100; is 84 31 22506 9051',
    'boss-corner: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; ' +
    'at 1000 500 0; at 1000 500 300; type 800; tool stCircle; type 24s; at 1000 500 800; at ' +
    '1200 500 800; type 200; tool stPushPull; at 1000 500 800; at 1000 500 1000; type 300; ' +
    'tool stMove; px 591.0 295.4; px 628.4 304.7; type 100; is 84 31 22506 9051',
    'slabflat-line: tool stLine; at 1000 600 0; at 0 600 0; at 0 0 0; at 1000 0 0; key ' +
    'escape; tool stArc; at 1000 0 0; at 1000 600 0; at 1300 300 0; type 300; tool stMove; ' +
    'px 446.7 492.8; px 420.7 510.8; type 100; is 15 1 3792 890',
    'slabflat-arcend: tool stLine; at 1000 600 0; at 0 600 0; at 0 0 0; at 1000 0 0; key ' +
    'escape; tool stArc; at 1000 0 0; at 1000 600 0; at 1300 300 0; type 300; tool stMove; ' +
    'px 525.6 523.3; px 559.2 536.4; type 100; is 15 1 3648 774',
    'cut-arc: tool stCircle; type 24s; at 500 500 0; at 900 500 0; type 400; tool stLine; at ' +
    '100 500 0; at 900 500 0; key escape; tool stMove; at 741.4 185.4 0; at 941.4 185.4 0; ' +
    'type 200; is 25 2 3306 497',
    'boss-low: tool stRectangle; at 0 0 0; at 900 500 0; type 2000,1000; tool stPushPull; at ' +
    '1000 500 0; at 1000 500 300; type 800; tool stCircle; type 24s; at 1000 500 800; at ' +
    '1200 500 800; type 200; tool stPushPull; at 1000 500 800; at 1000 500 1000; type 300; ' +
    'tool stMove; at 1141.4 358.6 800; at 1341.4 358.6 800; type 100; is 84 31 25296 9186',
    'slab-toparc: tool stLine; at 1000 600 0; at 0 600 0; at 0 0 0; at 1000 0 0; key escape; ' +
    'tool stArc; at 1000 0 0; at 1000 600 0; at 1300 300 0; type 300; tool stPushPull; at ' +
    '700 300 0; at 700 300 300; type 500; tool stMove; at 1181.1 64 500; at 1381.1 64 500; ' +
    'type 100; is 45 17 14900 3362',
    'hexside-turn: tool stPolygon; type 6s; at 500 500 0; at 900 500 0; type 400; tool ' +
    'stPushPull; at 500 500 0; at 500 500 300; type 500; tool stSelect; at 800 326.8 250; ' +
    'tool stRotate; at 500 500 500; at 900 500 500; at 846.4 700 500; type 30; is 18 8 7800 ' +
    '2031');
