const problem = {
  "id": "path",
  "revision": 1,
  "change": "initial",
  "title": "折线的最短长度",
  "grade": "初中压轴",
  "tags": [
    "轴对称",
    "最值"
  ],
  "source": "mathku 原创契约示例",
  "stem": "在平面直角坐标系中，$O(0,0), E(8,0), A(0,3), B(8,3)$。点 $P(x,0)$ 在线段 $OE$ 上运动。",
  "parts": [
    {
      "id": "p1",
      "prompt": "用含 $x$ 的式子表示 $PA+PB$，并写出 $x$ 的范围。",
      "links": []
    },
    {
      "id": "p2",
      "prompt": "求 $PA+PB$ 的最小值和此时点 $P$ 的坐标。",
      "links": [
        {
          "kind": "requires",
          "problemId": "path",
          "partId": "p1",
          "publicResult": "$PA+PB=\\sqrt{x^2+9}+\\sqrt{(8-x)^2+9}$，其中 $0\\le x\\le8$。"
        }
      ]
    }
  ],
  "solutions": [
    {
      "id": "distance",
      "partIds": [
        "p1"
      ],
      "label": "解法一",
      "hint": "把两段距离分别看作直角三角形的斜边，端点情形可用距离公式。",
      "steps": [
        "读出横向距离 $x$ 与 $8-x$。",
        "两段的纵向距离均为 $3$。",
        "分别计算长度，求和并限制动点范围。"
      ],
      "proof": "由两点距离公式，$PA=\\sqrt{x^2+9}$，$PB=\\sqrt{(8-x)^2+9}$，所以 $PA+PB=\\sqrt{x^2+9}+\\sqrt{(8-x)^2+9}$。因 $P\\in OE$（含两端点），$0\\le x\\le8$。",
      "pitfall": "不要漏掉端点。"
    },
    {
      "id": "mirror",
      "partIds": [
        "p2"
      ],
      "label": "解法一",
      "hint": "能否把折线的一段换到直线 $OE$ 的另一侧，且保持长度不变？",
      "steps": [
        "作 $A$ 关于 $x$ 轴的对称点 $M(0,-3)$。",
        "用 $PM$ 代替 $PA$，比较 $PM+PB$ 与 $MB$。",
        "求线段 $MB$ 与 $OE$ 的交点并检验等号。"
      ],
      "proof": "轴对称给出 $PA=PM$。由三角不等式，$PA+PB=PM+PB\\ge MB=\\sqrt{8^2+6^2}=10$。等号当且仅当 $P$ 在线段 $MB$ 上。$M,B$ 的纵坐标互为相反数，故与横轴的交点为中点 $(4,0)$，它在线段 $OE$ 上。所以最小值为 $10$，此时 $P(4,0)$。",
      "pitfall": "仅有下界不够，还需说明交点在允许范围内。"
    },
    {
      "id": "square",
      "partIds": [
        "p2"
      ],
      "label": "解法二",
      "hint": "利用第 1 问，把乘积与 $x(8-x)+9$ 比较。",
      "steps": [
        "设 $u=x,v=8-x$，则 $u+v=8$。",
        "展开 $(u^2+9)(v^2+9)-(uv+9)^2$。",
        "代入 $(PA+PB)^2$ 求下界，再解等号条件。"
      ],
      "proof": "令 $u=x,v=8-x$，均非负。因 $(u^2+9)(v^2+9)-(uv+9)^2=9(u-v)^2\\ge0$，且 $uv+9>0$，故 $PA\\cdot PB\\ge uv+9$。于是 $(PA+PB)^2\\ge u^2+v^2+18+2(uv+9)=(u+v)^2+36=100$。等号当且仅当 $u=v=4$，故在 $P(4,0)$ 处取得最小值 $10$。",
      "pitfall": "开平方前应检查两边的符号。"
    }
  ],
  "scene": {
    "version": 1,
    "id": "path_scene",
    "source": {
      "type": "commands",
      "commands": [
        "O=(0,0)",
        "E=(8,0)",
        "A=(0,3)",
        "B=(8,3)",
        "s=Segment(O,E)",
        "P=Point(s)",
        "f=Segment(A,P)",
        "g=Segment(P,B)",
        "d=Distance(A,P)+Distance(P,B)",
        "M=(0,-3)",
        "n=Segment(M,B)",
        "h=Segment(M,P)"
      ]
    },
    "bounds": {
      "xmin": -2,
      "xmax": 10,
      "ymin": -4,
      "ymax": 4
    },
    "parameters": [
      {
        "id": "x",
        "label": "x_P",
        "min": 0,
        "max": 8,
        "step": 0.01,
        "initial": 2,
        "binding": {
          "kind": "pointOnHorizontal",
          "name": "P",
          "y": 0
        }
      }
    ],
    "metrics": [
      {
        "id": "total",
        "label": "PA+PB",
        "object": "d",
        "unit": "length"
      }
    ],
    "layers": [
      {
        "level": 2,
        "solutionId": "mirror",
        "objects": [
          "M",
          "n",
          "h"
        ]
      }
    ],
    "traces": [],
    "alt": "O、E 是水平线段的左右端点，长度为 8。A、B 分别在 O、E 正上方 3 个单位。折线从 A 经线段上的 P 连到 B。"
  },
  "images": [],
  "links": [],
  "categoryIds": [
    "junior",
    "ch1",
    "distance_formula",
    "minimum",
    "reflection",
    "comparison"
  ]
};
