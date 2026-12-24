extends Control
## Route map (Slay the Spire style) drawn over the Infinity Track subway map.
##
## RunManager (use_route_map) sends every car's EXIT here instead of straight to the next car. The player picks one of the
## stations reachable from the current one; the silver train drives along the subway line to it, then the node's car loads
## (RunManager.enter_route_car). Enemy / Elite / Mystery nodes draw from the existing car pool, Treasure loads
## scenes/treasure_car_1.tscn, Shop loads scenes/shop_car_1.tscn, and every route ends at the Boss at THE INFINITY CORE.
##
## Node slots and the track polylines between them are baked below (traced once from the subway map image, in map pixels).
## Each run (and each new floor after a boss) picks a random subset of them as the routes. Rules enforced on every map:
## every route starts on an Enemy car, has at least min_shops Shops and min_treasures Treasure rooms, and all routes meet
## at the Boss. The map always contains at least one of every icon.

const SCENE := "res://scenes/route_map.tscn"
const RitualBlessing := preload("res://scripts/ritual_blessing.gd") # Ritual Room (ritual_car_1)
const SHOP_SCENE := "res://scenes/shop_car_1.tscn"
const ARMORY_SCENE := "res://scenes/armory_car_1.tscn"
const MAGIC_SCENE := "res://scenes/magic_shop_car_1.tscn"
const TREASURE_SCENE := "res://scenes/treasure_car_1.tscn"
const Ascension := preload("res://scripts/ascension.gd")
const MAP_PATH := "res://pics/infinity_track_station_map.png"
const MAP_SIZE := Vector2(2720, 1530)
const FONT_PATH := "res://fonts/frosty_ui.tres"

enum Kind { ENEMY, ELITE, BOSS, MYSTERY, TREASURE, SHOP }

## Icon files in pics/ and the crop (x, y, w, h in the 2048x2048 source) that trims the black border.
const ICON_FILES := {
	"enemy": ["res://pics/Gemini_Generated_Image_lwg0oglwg0oglwg0 (1).jpeg", Rect2i(174, 535, 1698, 982)],
	"elite": ["res://pics/Gemini_Generated_Image_lwg0oglwg0oglwg0 (3).jpeg", Rect2i(468, 263, 1112, 1509)],
	"boss": ["res://pics/Gemini_Generated_Image_lwg0oglwg0oglwg0.jpeg", Rect2i(523, 266, 1001, 1563)],
	"mystery": ["res://pics/Gemini_Generated_Image_lwg0oglwg0oglwg0 (2).jpeg", Rect2i(423, 343, 1202, 1362)],
	"treasure": ["res://pics/Gemini_Generated_Image_hh0sizhh0sizhh0s.jpeg", Rect2i(342, 492, 1363, 1087)],
	"shop": ["res://pics/Gemini_Generated_Image_r24buer24buer24b (1).jpeg", Rect2i(348, 380, 1349, 1288)],
	"train": ["res://pics/Gemini_Generated_Image_akz8uqakz8uqakz8.jpeg", Rect2i(145, 788, 1757, 471)],
}
const KIND_ICON := {Kind.ENEMY: "enemy", Kind.ELITE: "elite", Kind.BOSS: "boss", Kind.MYSTERY: "mystery", Kind.TREASURE: "treasure", Kind.SHOP: "shop"}
const KIND_NAME := {
	Kind.ENEMY: "ENEMY CAR", Kind.ELITE: "ELITE CAR", Kind.BOSS: "BOSS - THE INFINITY CORE",
	Kind.MYSTERY: "MYSTERY CAR", Kind.TREASURE: "TREASURE VAULT", Kind.SHOP: "STATION SHOP",
}
const KIND_COLOR := {
	Kind.ENEMY: Color(0.15, 0.9, 1.0), Kind.ELITE: Color(1.0, 0.55, 0.1), Kind.BOSS: Color(1.0, 0.15, 0.2),
	Kind.MYSTERY: Color(0.92, 0.95, 1.0), Kind.TREASURE: Color(1.0, 0.8, 0.15), Kind.SHOP: Color(0.35, 1.0, 0.55),
}

## Slot 52 = the Boss (THE INFINITY CORE), slot 53 = the start (Terminal Zero). Slots 0..51 are the route stations,
## layer 0 (outer ring, all Enemy cars) to layer 7 (next to the core, all Shops).
const BOSS_SLOT := 52
const START_SLOT := 53
const LAST_LAYER := 7
const LAYER_OF: Array = [0,0,0,0,0,0,0,0,1,1,1,1,1,1,1,1,2,2,2,2,2,2,2,3,3,3,3,3,3,3,4,4,4,4,4,4,5,5,5,5,5,5,6,6,6,6,6,7,7,7,7,7]
## Flat x,y map-pixel position per slot.
const POS: Array = [2470,806,2122,1170,1346,1388,560,1214,236,772,532,292,1354,142,2154,330,2184,1070,1564,1316,820,1234,394,878,542,486,1152,236,1892,298,2306,664,2196,786,1884,1140,1188,1228,638,968,578,578,1166,296,1884,408,1928,1020,1388,1180,796,1054,642,700,1022,410,1632,398,2066,662,1940,774,1630,1056,1070,1052,776,772,1068,490,1648,484,1704,934,1272,1026,920,858,1012,606,1438,512,1790,684,1708,772,1458,958,1072,886,1070,656,1464,584,1520,864,1242,882,1122,752,1336,662,1570,712,1356,772,606,490]
## [from slot, to slot, flat x,y polyline following the subway lines].
const EDGES: Array = [
	[0, 8, [2470,806,2448,810,2412,796,2336,800,2326,806,2300,834,2288,892,2276,906,2276,924,2270,938,2196,1042,2184,1070]],
	[0, 15, [2470,806,2450,810,2432,804,2424,796,2384,800,2326,796,2322,734,2306,664]],
	[1, 8, [2122,1170,2094,1168,2092,1160,2184,1070]],
	[1, 9, [2122,1170,2096,1170,2090,1162,2056,1162,1984,1200,1928,1222,1804,1254,1676,1266,1664,1278,1606,1284,1560,1306,1558,1314,1564,1316]],
	[2, 9, [1346,1388,1348,1384,1370,1384,1376,1378,1368,1366,1368,1354,1376,1346,1384,1346,1388,1336,1398,1330,1530,1328,1534,1332,1552,1314,1564,1316]],
	[2, 10, [1346,1388,1332,1388,1328,1384,1328,1370,1318,1360,1308,1326,1286,1324,1270,1310,1072,1308,1056,1292,1054,1284,1034,1284,1022,1272,928,1262,820,1234]],
	[3, 10, [560,1214,546,1180,546,1130,576,1130,590,1114,644,1154,700,1184,710,1184,720,1194,734,1194,756,1210,820,1234]],
	[3, 11, [560,1214,546,1188,546,1130,578,1128,588,1114,502,1028,486,1006,452,954,426,876,422,872,406,872,394,878]],
	[4, 11, [236,772,366,770,374,778,410,778,414,784,422,870,394,878]],
	[4, 12, [236,772,412,770,420,774,436,680,454,628,490,558,542,486]],
	[5, 12, [532,292,502,326,508,332,524,334,592,402,628,404,610,426,542,486]],
	[5, 13, [532,292,552,270,552,244,548,240,558,234,672,194,782,172,786,168,890,160,1178,160,1186,168,1204,170,1204,196,1208,200,1174,218,1152,236]],
	[6, 13, [1354,142,1350,160,1318,192,1238,196,1202,204,1174,218,1152,236]],
	[6, 14, [1354,142,1354,262,1728,264,1850,282,1892,298]],
	[7, 14, [2154,330,2152,336,2132,338,2048,338,2042,332,1984,336,1964,322,1892,298]],
	[7, 15, [2154,330,2158,354,2176,372,2188,374,2190,382,2188,398,2164,422,2144,422,2142,428,2218,504,2238,530,2264,570,2306,664]],
	[8, 16, [2184,1070,2184,1062,2154,1038,2154,1004,2206,918,2228,844,2228,836,2202,810,2196,786]],
	[8, 17, [2184,1070,2174,1070,2134,1110,2046,1168,2028,1150,1900,1150,1882,1148,1884,1140]],
	[9, 17, [1564,1316,1558,1314,1558,1308,1568,1298,1618,1280,1618,1268,1636,1254,1636,1228,1664,1226,1668,1212,1694,1212,1698,1208,1702,1200,1700,1176,1834,1176,1838,1170,1872,1168,1874,1154,1882,1148,1884,1140]],
	[9, 18, [1564,1316,1552,1314,1534,1332,1498,1328,1414,1330,1412,1318,1350,1318,1346,1308,1328,1306,1324,1294,1308,1282,1226,1282,1220,1276,1220,1264,1228,1258,1226,1216,1212,1216,1188,1228]],
	[10, 18, [820,1234,898,1254,950,1260,954,1264,1002,1266,1010,1270,1074,1270,1086,1282,1216,1282,1218,1266,1228,1258,1228,1218,1212,1216,1188,1228]],
	[10, 19, [820,1234,756,1210,738,1194,720,1194,710,1184,700,1184,664,1164,584,1108,538,1064,542,1056,620,1056,626,1050,638,1050,638,968]],
	[11, 19, [394,878,422,872,430,880,456,952,492,1010,530,1056,620,1056,626,1050,638,1050,638,968]],
	[11, 20, [394,878,402,872,422,870,422,828,416,788,424,778,432,698,454,628,468,606,476,582,480,578,522,578,536,586,552,574,578,578]],
	[12, 21, [542,486,608,426,672,380,752,336,858,296,966,270,1060,264,1134,264,1138,268,1138,290,1166,296]],
	[13, 21, [1152,236,1144,262,1138,268,1138,290,1166,296]],
	[13, 22, [1152,236,1144,252,1146,262,1354,262,1384,300,1384,354,1420,358,1428,366,1542,366,1566,386,1570,396,1624,396,1634,406,1884,408]],
	[14, 21, [1892,298,1836,282,1800,280,1794,274,1690,264,1148,264,1138,268,1138,290,1166,296]],
	[15, 16, [2306,664,2320,742,2320,764,2306,766,2294,778,2276,778,2258,796,2198,796,2196,786]],
	[15, 22, [2306,664,2268,582,2242,540,2208,496,2132,422,1956,422,1942,408,1884,408]],
	[16, 23, [2196,786,2180,800,2170,800,2150,820,2108,820,2088,840,2074,846,2058,906,2014,982,1962,1034,1940,1048,1932,1042,1928,1020]],
	[16, 29, [2196,786,2178,786,2168,796,2118,798,2096,782,2096,772,2078,754,2062,750,2054,736,2054,696,2064,678,2066,662]],
	[17, 23, [1884,1140,1902,1102,1894,1080,1938,1048,1928,1032,1928,1020]],
	[17, 24, [1884,1140,1872,1122,1844,1122,1834,1110,1818,1110,1762,1130,1668,1144,1636,1144,1602,1172,1516,1174,1496,1192,1494,1204,1478,1216,1460,1216,1448,1210,1434,1196,1432,1184,1408,1176,1388,1180]],
	[18, 24, [1188,1228,1200,1228,1212,1216,1232,1216,1238,1222,1304,1218,1318,1206,1332,1206,1388,1180]],
	[18, 25, [1188,1228,1196,1220,1196,1158,1174,1156,1172,1144,1150,1140,1128,1118,1126,1088,870,1088,846,1076,812,1076,808,1064,796,1064,796,1054]],
	[19, 25, [638,968,652,968,656,972,658,1032,670,1044,682,1044,694,1056,796,1054]],
	[19, 26, [638,968,646,962,670,962,674,958,694,962,718,938,742,936,720,914,704,888,700,860,714,852,732,860,742,850,758,848,758,820,764,814,760,804,776,796,776,764,780,758,778,752,752,748,718,710,662,710,642,700]],
	[20, 27, [578,578,584,586,608,586,616,578,794,580,798,576,840,576,844,568,868,568,880,580,886,580,888,572,900,566,1056,566,1060,562,1060,516,1080,468,1056,444,1048,442,1026,420,1022,410]],
	[21, 28, [1166,296,1146,296,1140,308,1154,334,1180,356,1226,372,1314,372,1328,382,1336,382,1370,414,1378,414,1390,402,1390,390,1402,374,1420,366,1542,366,1566,386,1570,396,1632,398]],
	[22, 28, [1884,408,1680,410,1634,406,1632,398]],
	[22, 29, [1884,408,1868,422,1824,422,1816,434,1810,462,1820,468,1840,468,1840,484,1848,492,1872,492,1876,496,1880,610,1886,616,1890,642,1922,662,1940,680,2062,680,2066,662]],
	[23, 30, [1928,1020,1928,1038,1940,1048,1962,1034,2014,982,2058,904,2074,838,2062,826,2048,824,2024,800,1946,796,1940,774]],
	[23, 31, [1928,1020,1928,1038,1938,1048,1860,1096,1778,1126,1668,1144,1630,1142,1630,1056]],
	[24, 31, [1388,1180,1394,1176,1424,1176,1442,1194,1448,1210,1460,1216,1478,1216,1498,1200,1502,1186,1516,1174,1592,1174,1614,1166,1624,1154,1626,1064,1630,1056]],
	[24, 32, [1388,1180,1374,1184,1362,1172,1358,1148,1350,1144,1160,1142,1152,1134,1144,1134,1128,1118,1128,1090,1112,1074,1092,1074,1090,1052,1070,1052]],
	[25, 32, [796,1054,796,1062,808,1064,812,1076,1018,1076,1082,1074,1092,1054,1070,1052]],
	[26, 33, [642,700,652,710,718,710,752,748,780,754,776,772]],
	[26, 34, [642,700,834,700,858,670,972,670,998,644,1010,616,1060,562,1060,516,1068,490]],
	[27, 34, [1022,410,1030,424,1080,468,1068,490]],
	[27, 35, [1022,410,1048,442,1068,448,1220,450,1248,476,1250,488,1386,488,1392,494,1454,498,1462,490,1484,488,1636,488,1648,484]],
	[28, 34, [1632,398,1572,398,1552,372,1538,366,1420,366,1404,372,1392,384,1380,398,1378,414,1316,414,1310,408,1204,408,1156,418,1100,450,1080,470,1068,490]],
	[28, 35, [1632,398,1638,410,1664,412,1664,450,1654,470,1654,482,1648,484]],
	[29, 30, [2066,662,2066,674,2056,686,2010,690,2000,700,1968,700,1966,714,1982,740,1986,762,1956,760,1950,766,1940,766,1940,774]],
	[29, 35, [2066,662,2062,680,1936,674,1882,634,1822,614,1772,606,1696,604,1664,572,1664,562,1654,544,1654,486,1648,484]],
	[30, 36, [1940,774,1938,790,1928,800,1886,800,1864,826,1842,826,1840,838,1844,846,1834,856,1768,856,1754,870,1754,878,1710,920,1704,934]],
	[30, 41, [1940,774,1896,730,1814,694,1798,692,1790,684]],
	[31, 36, [1630,1056,1630,1002,1694,938,1704,934]],
	[31, 37, [1630,1056,1622,1008,1528,1010,1452,1036,1298,1038,1272,1026]],
	[32, 37, [1070,1052,1106,1052,1128,1038,1202,1038,1206,1034,1268,1044,1278,1030,1272,1026]],
	[32, 38, [1070,1052,1100,1052,1120,1038,1122,1030,958,862,928,862,920,858]],
	[33, 38, [776,772,800,798,812,798,818,804,832,802,846,788,878,788,886,780,898,788,910,788,948,818,956,852,954,860,920,858]],
	[33, 39, [776,772,786,750,890,750,896,744,926,744,932,738,932,712,956,710,972,694,1004,622,1014,612,1012,606]],
	[34, 39, [1068,490,1060,516,1060,562,1026,600,1012,606]],
	[34, 40, [1068,490,1100,450,1220,450,1248,476,1250,488,1386,488,1392,494,1438,500,1438,512]],
	[35, 40, [1648,484,1462,490,1438,512]],
	[35, 41, [1648,484,1658,490,1658,556,1664,562,1666,576,1716,628,1746,678,1778,678,1790,684]],
	[36, 42, [1704,934,1704,888,1716,866,1728,826,1728,778,1720,770,1708,772]],
	[36, 43, [1704,934,1674,934,1652,956,1482,956,1460,948,1458,958]],
	[37, 43, [1272,1026,1262,1010,1266,1006,1286,1006,1300,992,1388,990,1426,954,1430,940,1454,940,1458,944,1458,958]],
	[37, 44, [1272,1026,1252,1004,1250,976,1232,956,1236,950,1234,942,1220,928,1220,918,1198,896,1094,894,1088,888,1072,886]],
	[38, 44, [920,858,1016,860,1034,874,1046,874,1072,886]],
	[38, 45, [920,858,954,860,976,838,976,822,984,814,986,750,1022,712,1044,704,1068,702,1070,656]],
	[39, 45, [1012,606,1052,606,1066,598,1070,656]],
	[39, 46, [1012,606,1052,606,1088,576,1360,576,1366,580,1462,576,1464,584]],
	[40, 45, [1438,512,1438,500,1314,494,1232,508,1206,520,1178,526,1124,552,1096,576,1088,576,1070,590,1070,656]],
	[41, 42, [1790,684,1790,702,1784,708,1762,708,1754,716,1736,716,1730,722,1718,758,1708,772]],
	[41, 46, [1790,684,1750,684,1744,678,1724,678,1660,614,1648,610,1540,608,1508,576,1480,576,1464,584]],
	[42, 47, [1708,772,1704,828,1694,854,1540,854,1520,864]],
	[42, 51, [1708,772,1720,750,1710,714,1664,710,1636,694,1566,694,1564,700,1570,712]],
	[43, 47, [1458,958,1458,938,1442,920,1438,890,1428,880,1426,860,1440,856,1504,856,1520,864]],
	[43, 48, [1458,958,1458,944,1426,906,1426,886,1422,882,1242,882]],
	[44, 48, [1072,886,1092,886,1096,882,1242,882]],
	[44, 49, [1072,886,1072,872,1060,860,1060,844,1070,834,1070,758,1114,756,1122,752]],
	[45, 49, [1070,656,1070,746,1084,754,1114,756,1122,752]],
	[45, 50, [1070,656,1072,670,1320,670,1336,662]],
	[46, 50, [1464,584,1462,576,1396,576,1362,610,1362,660,1336,662]],
	[46, 51, [1464,584,1472,590,1508,590,1520,602,1522,676,1548,702,1570,712]],
	[47, 52, [1520,864,1510,854,1386,854,1360,832,1360,780,1356,772]],
	[48, 52, [1242,882,1256,870,1256,856,1248,846,1260,834,1262,784,1270,778,1296,778,1310,768,1322,766,1356,772]],
	[49, 52, [1122,752,1240,756,1266,778,1296,778,1310,768,1322,766,1356,772]],
	[50, 52, [1336,662,1336,680,1358,702,1360,720,1350,726,1350,736,1342,740,1344,754,1356,772]],
	[51, 52, [1570,712,1548,712,1530,694,1514,694,1506,686,1372,688,1356,700,1360,720,1350,726,1350,736,1342,740,1342,752,1356,772]],
	[53, 0, [606,490,608,524,622,536,728,538,764,544,820,572,856,608,870,638,888,638,892,642,980,642,1008,670,1406,670,1422,678,1686,678,1700,692,1716,692,1740,714,1772,718,1810,736,1868,796,2378,800,2424,796,2450,810,2470,806]],
	[53, 1, [606,490,608,524,622,536,728,538,776,552,826,578,856,608,870,638,982,644,1008,670,1298,672,1304,678,1526,678,1542,694,1636,694,1672,712,1744,716,1776,724,1826,752,1872,800,2024,800,2042,818,2116,820,2118,860,2142,878,2142,924,2156,934,2184,934,2192,940,2190,954,2154,1010,2154,1040,2166,1052,2176,1054,2178,1062,2164,1076,2156,1096,2092,1160,2094,1168,2122,1170]],
	[53, 2, [606,490,608,524,626,540,716,540,764,548,800,564,814,578,826,578,856,608,872,640,872,748,984,854,998,872,998,888,1014,904,1022,922,1122,1024,1122,1036,1090,1068,1086,1144,1080,1158,1058,1182,1064,1190,1082,1190,1086,1194,1086,1218,1076,1238,1070,1268,1086,1282,1114,1282,1122,1286,1138,1308,1270,1310,1286,1324,1306,1324,1316,1334,1318,1360,1326,1368,1334,1368,1334,1382,1346,1388]],
	[53, 3, [606,490,602,488,602,460,580,452,522,512,490,558,486,572,468,598,468,606,460,614,430,696,424,778,416,788,422,872,452,954,502,1028,588,1114,576,1130,546,1132,546,1184,560,1214]],
	[53, 4, [606,490,602,488,602,460,580,452,516,516,468,586,468,594,444,640,432,680,420,774,394,774,390,770,236,772]],
	[53, 5, [606,490,604,460,588,456,584,448,628,404,624,400,586,398,520,332,502,326,532,292]],
	[53, 6, [606,490,602,488,602,460,590,458,584,448,648,396,752,336,828,304,942,276,1024,266,1138,262,1168,222,1202,204,1226,198,1288,198,1294,192,1318,192,1350,160,1354,142]],
	[53, 7, [606,490,608,524,622,536,754,542,832,576,840,576,844,568,868,568,880,580,886,580,888,572,896,570,1106,566,1124,552,1168,530,1268,500,1314,494,1454,498,1462,490,1578,490,1622,446,1658,428,1792,428,1824,396,1826,384,1840,364,1854,352,1880,340,1998,338,2004,332,2138,338,2152,336,2154,330]]
]

@export_group("Route rules")
## Distinct starting stations (one route is walked from each; routes can merge).
@export var route_count: int = 5
@export var min_shops: int = 0
## Most Shops allowed on any one route before the boss (extra Shops beyond this become Enemy cars).
@export var max_shops: int = 2
## Chance (0-1) per station that it gets one extra link to another station on the next layer, so you can switch routes later on.
@export_range(0.0, 1.0, 0.01) var extra_branch_chance: float = 0.5
## Chance (0-1) that each node on shop_layer is a Shop; the rest become Enemy cars, so some routes end up with 0 Shops.
@export_range(0.0, 1.0, 0.01) var shop_layer_chance: float = 0.6
@export var min_treasures: int = 1
## Most Treasure rooms allowed on any one route (extras beyond this become Enemy cars). Dec 22: every route has 1-2.
@export var max_treasures: int = 2
## Layer that is Treasure on every route / layer that is a Shop on every route (the rest is random and repaired to meet the minimums).
@export var treasure_layer: int = 4
@export var shop_layer: int = 7
## Random node weights for the other layers. Elites only from elite_min_layer on.
@export var weight_enemy: float = 55.0
@export var weight_mystery: float = 22.0
@export var weight_elite: float = 15.0
@export var weight_extra_shop: float = 4.0
@export var weight_extra_treasure: float = 4.0
@export var elite_min_layer: int = 3
@export var max_elites: int = 4
## Elite / miniboss cars (Forest Monster, Abominable Snowman, the Fishing Car's Techno-Angler). Never drawn by Enemy nodes.
@export var elite_scenes: Array[String] = ["res://scenes/jungle_car_1.tscn", "res://scenes/island_car_1.tscn", "res://scenes/hivemind_car_1.tscn", "res://scenes/broken_car_1.tscn", "res://scenes/fishing_car_1.tscn"]
## Gremlin (goblin icon) cars. Enemy nodes load only these.
@export var enemy_scenes: Array[String] = ["res://scenes/ocean_car_1.tscn", "res://scenes/ikea_car_1.tscn", "res://scenes/asylum_car_1.tscn", "res://scenes/cat_car_1.tscn", "res://scenes/blocky_car_1.tscn", "res://scenes/lava_car_1.tscn", "res://scenes/cryo_car_1.tscn", "res://scenes/gravity_car_1.tscn", "res://scenes/backrooms_car_1.tscn", "res://scenes/western_car_1.tscn"]
## Mystery (? icon) cars. Mystery nodes load only these.
@export var mystery_scenes: Array[String] = ["res://scenes/mirror_car_1.tscn", "res://scenes/casino_car_1.tscn", "res://scenes/mario_car_1.tscn", "res://scenes/kart_car_1.tscn", "res://scenes/horse_car_1.tscn", "res://scenes/doom_car_1.tscn", "res://scenes/red_light_car_1.tscn", "res://scenes/woods_car_1.tscn"]
## Boss (crowned skull) cars. The Asylum return only comes up once its first visit has.
@export var boss_scenes: Array[String] = ["res://scenes/reactor_car_1.tscn", "res://scenes/frost_car_1.tscn", "res://scenes/conductor_car_1.tscn", "res://scenes/knight_car_1.tscn", "res://scenes/lost_city_car_1.tscn", "res://scenes/asylum_return_car_1.tscn", "res://scenes/kaiju_car_1.tscn", "res://scenes/you_boss_car_1.tscn"]
## Dec 23 three-route split: Boss Cars cleared 0 / 1 / 2 pick route 1 / 2 / 3. Enemy, Elite (miniboss), Mystery and Boss nodes draw only
## from that route's lists (Shops and Treasure rooms are unchanged). Endless mode uses the full lists above.
@export_group("Route Pools")
@export var route1_enemy: Array[String] = ["res://scenes/ikea_car_1.tscn", "res://scenes/asylum_car_1.tscn", "res://scenes/cat_car_1.tscn", "res://scenes/western_car_1.tscn"]
@export var route1_elite: Array[String] = ["res://scenes/broken_car_1.tscn", "res://scenes/jungle_car_1.tscn"]
@export var route1_mystery: Array[String] = ["res://scenes/casino_car_1.tscn", "res://scenes/kart_car_1.tscn", "res://scenes/woods_car_1.tscn"]
@export var route1_boss: Array[String] = ["res://scenes/reactor_car_1.tscn", "res://scenes/lost_city_car_1.tscn", "res://scenes/asylum_return_car_1.tscn"]
@export var route2_enemy: Array[String] = ["res://scenes/ocean_car_1.tscn", "res://scenes/cryo_car_1.tscn", "res://scenes/backrooms_car_1.tscn", "res://scenes/wildgrass_car_1.tscn"]
@export var route2_elite: Array[String] = ["res://scenes/fishing_car_1.tscn", "res://scenes/island_car_1.tscn"]
@export var route2_mystery: Array[String] = ["res://scenes/mirror_car_1.tscn", "res://scenes/doom_car_1.tscn", "res://scenes/horse_car_1.tscn"]
@export var route2_boss: Array[String] = ["res://scenes/frost_car_1.tscn", "res://scenes/conductor_car_1.tscn", "res://scenes/knight_car_1.tscn", "res://scenes/kaiju_car_1.tscn"]
@export var route3_enemy: Array[String] = ["res://scenes/gravity_car_1.tscn", "res://scenes/blocky_car_1.tscn", "res://scenes/lava_car_1.tscn", "res://scenes/jungle_car_1.tscn"]
@export var route3_elite: Array[String] = ["res://scenes/hivemind_car_1.tscn", "res://scenes/kaiju_car_1.tscn"]
@export var route3_mystery: Array[String] = ["res://scenes/red_light_car_1.tscn", "res://scenes/mario_car_1.tscn"]
@export var route3_boss: Array[String] = ["res://scenes/you_boss_car_1.tscn"]
@export var use_route_pools: bool = true
@export_group("")
## Final boss: after this many Boss Cars are cleared in a run (RunManager.boss_cars_cleared), every boss node leads to final_boss_scene
## (the "You" fight) and it is left out of the random boss pool before that. "" = no final boss.
@export var final_boss_scene: String = "res://scenes/you_boss_car_1.tscn"
@export var final_boss_after_cars: int = 2 # Dec 23: three-route split, route 3 (3rd Boss Car) ends on You
## What a Mystery node turns out to be when picked.
@export var mystery_enemy_chance: float = 0.55
@export var mystery_elite_chance: float = 0.10
@export var mystery_shop_chance: float = 0.15
@export var mystery_treasure_chance: float = 0.20

@export_group("Look")
@export var node_radius: float = 62.0
@export var circle_padding: float = 1.2 # circle radius = icon half-size * this
@export var icon_size: float = 104.0
@export var boss_scale: float = 1.5
@export var train_length: float = 138.0 # 40% smaller than the old 230
@export var station_offset: Vector2 = Vector2.ZERO # shifts every station on the map background (map px)
@export var station_scale: float = 1.0 # spreads / tightens the station layout around the map centre (Infinity Core)
@export var map_zoom: float = 1.5 # +50% zoom on the route map
@export var map_zoom_min: float = 1.0 # 1.0 = whole map fits the screen
@export var map_zoom_max: float = 3.0
@export var zoom_step: float = 1.15 # scale factor per mouse-wheel notch
@export var cam_follow_speed: float = 5.0 # how fast the view follows the train
@export_range(0.0, 1.0, 0.01) var map_alpha: float = 0.6 # fades the train map so icons read better
@export var train_circle_alpha: float = 0.55 # see-through black circle behind the train icon
@export_range(0.05, 2.0, 0.05) var small_icon_scale: float = 0.5 # non-boss map icons at 50%
@export_range(0.0, 1.0, 0.01) var circle_fade: float = 0.8 # circle fill alpha multiplier (0.8 = 20% more see-through)
@export var mark_color: Color = Color(1.0, 0.0, 0.8, 1.0) # neon magenta right-click mark
@export var path_light_width: float = 14.0 # glow width of the light along paths to a marked node
@export var path_light_alpha: float = 0.45
@export var drag_click_threshold: float = 6.0
@export var train_speed: float = 700.0
@export var min_travel_time: float = 1.0
@export var max_travel_time: float = 3.5
@export var arrive_pause: float = 0.5
@export var map_brightness: float = 0.8
@export var edge_color: Color = Color(1.0, 0.93, 0.72, 0.8)
@export var reach_color: Color = Color(0.35, 1.0, 1.0, 1.0)
@export var walked_color: Color = Color(1.0, 0.78, 0.2, 1.0)
@export_group("Shop choice")
## Clicking a Shop node asks which shop the train goes to. False = always the General Store, no popup.
@export var shop_choice_enabled: bool = true
@export var shop_choice_title: String = "CHOOSE A SHOP"
@export var shop_choice_general_label: String = "GENERAL STORE"
@export var shop_choice_armory_label: String = "ARMORY"
@export var shop_choice_magic_label: String = "MAGIC SHOP"
@export var shop_choice_magic_color: Color = Color(0.72, 0.45, 1.0)
@export var shop_choice_back_label: String = "BACK"
@export var shop_choice_button_size: Vector2 = Vector2(300.0, 96.0)
@export var shop_choice_general_color: Color = Color(0.35, 1.0, 0.55)
@export var shop_choice_armory_color: Color = Color(1.0, 0.66, 0.2)
@export var shop_choice_dim: float = 0.6

signal _shop_picked(scene: String)

# Run state, kept across scene changes. RunManager calls reset() when a run starts or ends.
static var graph: Dictionary = {}     # slot -> Kind
static var links: Array = []          # [from, to] pairs of the generated map
static var walked: Array = []         # links the train has driven
static var current: int = START_SLOT
static var visited: Dictionary = {}
static var used_scenes: Array[String] = []
static var last_scene: String = ""
## Dec 24: the car just picked for a mini boss (Elite) node, "" for any other node. A boss car picked this way (Kaiju on route 3) is only a
## mini boss: RunManager does not count its defeat as a cleared Boss Car and Ascension 25 does not queue a second boss fight for it.
static var mini_boss_scene: String = ""
static var floor_no: int = 1
static var _marked: Dictionary = {}   # right-click marked slots, kept for the whole run

static func reset() -> void:
	graph.clear()
	links.clear()
	walked.clear()
	visited.clear()
	_marked.clear()
	used_scenes.clear()
	mini_boss_scene = ""
	current = START_SLOT
	last_scene = ""
	floor_no = 1

var _kids: Dictionary = {}
var _edge_of: Dictionary = {}
var _smooth_cache: Dictionary = {}
var _tex: Dictionary = {}
var _alive: Dictionary = {}
var _reach: Array = []
var _sel: int = -1
var _hover: int = -1
var _busy: bool = false
var _font: Font
var _icon_mat: ShaderMaterial
var _world: Node2D
var _edge_layer: Node2D
var _node_layer: Node2D
var _icons: Node2D
var _icon_of: Dictionary = {}
var _train: Sprite2D
var _info: Label
var _trav_pts: PackedVector2Array
var _trav_cum: PackedFloat32Array
var _cam: Vector2 = Vector2.ZERO
var _free_cam: bool = false
var _zoom: float = -1.0 # runtime zoom, starts at map_zoom
var _fitted_once: bool = false
var _rmb_down: bool = false
var _rmb_moved: float = 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var rm := get_node_or_null("/root/RunManager")
	if rm != null and not bool(rm.get("run_active")):
		rm.call("start_new_run") # opened on its own (test): start a run so the cars it loads have one
	for i in EDGES.size():
		var e: Array = EDGES[i]
		var a: int = e[0]
		var b: int = e[1]
		_edge_of[a * 100 + b] = i
		if not _kids.has(a):
			_kids[a] = []
		(_kids[a] as Array).append(b)
	if graph.is_empty() or current == BOSS_SLOT:
		if current == BOSS_SLOT:
			floor_no += 1 # the boss fell: a fresh map for the next floor
			current = START_SLOT
			visited.clear()
			walked.clear()
			_marked.clear() # boss fell: marks end with the old map
		_generate()
	_build_view()
	_refresh()
	resized.connect(_fit)
	_fit.call_deferred()

# ---------------------------------------------------------------- map generation

func _pos(slot: int) -> Vector2:
	var c := MAP_SIZE * 0.5
	return c + (Vector2(POS[slot * 2], POS[slot * 2 + 1]) - c) * station_scale + station_offset

var _gen_attempt: int = 0

func _generate() -> void:
	_gen_attempt = 0
	for attempt in 80:
		if _try_generate(attempt == 79):
			return
	push_warning("RouteMap: no layout met every rule")

func _try_generate(force: bool) -> bool:
	var rng := RandomNumberGenerator.new()
	var rm_seed := get_node_or_null("/root/RunManager")
	if rm_seed != null:
		_gen_attempt += 1
		var seed_parts: Array = [int(rm_seed.get("run_seed")), int(rm_seed.get("cars_entered")), _gen_attempt]
		if floor_no > 1:
			seed_parts.append(floor_no) # every floor gets its own map for the same run seed
		rng.seed = hash(seed_parts)
		seed(rng.seed)
	else:
		rng.randomize()
	var starts: Array = []
	for s in 52:
		if int(LAYER_OF[s]) == 0:
			starts.append(s)
	starts.shuffle()
	var used: Dictionary = {}
	var picked: Array = []
	var picked_keys: Dictionary = {}
	for r in mini(route_count, starts.size()):
		var cur: int = starts[r]
		used[cur] = true
		_add_link(picked, picked_keys, START_SLOT, cur)
		for layer in LAST_LAYER:
			var opts: Array = _kids.get(cur, [])
			if opts.is_empty():
				return false
			var fresh: Array = []
			for o in opts:
				if not used.has(o):
					fresh.append(o)
			var pool: Array = fresh if (not fresh.is_empty() and rng.randf() < 0.75) else opts
			var nxt: int = pool[rng.randi() % pool.size()]
			_add_link(picked, picked_keys, cur, nxt)
			used[nxt] = true
			cur = nxt
		_add_link(picked, picked_keys, cur, BOSS_SLOT)
	# extra branches: let routes cross, so the player can hop onto another route on a later layer
	for a_slot in used.keys():
		if int(LAYER_OF[a_slot]) >= LAST_LAYER or rng.randf() >= extra_branch_chance:
			continue
		var alts: Array = []
		for o in _kids.get(a_slot, []):
			if used.has(o) and not picked_keys.has(int(a_slot) * 100 + int(o)):
				alts.append(o)
		if not alts.is_empty():
			_add_link(picked, picked_keys, a_slot, alts[rng.randi() % alts.size()])
	if used.size() < 16 and not force:
		return false
	var by_layer: Array = []
	for l in LAST_LAYER + 1:
		by_layer.append([])
	var parents: Dictionary = {}
	for s in used.keys():
		(by_layer[int(LAYER_OF[s])] as Array).append(s)
	for l in picked:
		var to: int = l[1]
		if to != BOSS_SLOT and l[0] != START_SLOT:
			if not parents.has(to):
				parents[to] = []
			(parents[to] as Array).append(l[0])
	# base types
	var kinds: Dictionary = {}
	var elites := 0
	for s in used.keys():
		var layer: int = LAYER_OF[s]
		var k: int = Kind.ENEMY
		if layer == 0:
			k = Kind.ENEMY
		elif layer == treasure_layer:
			k = Kind.TREASURE
		elif layer == shop_layer:
			k = Kind.SHOP if rng.randf() < shop_layer_chance else Kind.ENEMY
		else:
			var w_e := weight_enemy
			var w_m := weight_mystery
			var w_el := weight_elite if (layer >= elite_min_layer and elites < max_elites) else 0.0
			var w_s := weight_extra_shop if layer >= 2 else 0.0
			var w_t := weight_extra_treasure
			var roll := rng.randf() * (w_e + w_m + w_el + w_s + w_t)
			if roll < w_e:
				k = Kind.ENEMY
			elif roll < w_e + w_m:
				k = Kind.MYSTERY
			elif roll < w_e + w_m + w_el:
				k = Kind.ELITE
				elites += 1
			elif roll < w_e + w_m + w_el + w_s:
				k = Kind.SHOP
			else:
				k = Kind.TREASURE
		kinds[s] = k
	kinds[BOSS_SLOT] = Kind.BOSS
	# repair: every route needs min_shops Shops and min_treasures Treasure rooms
	for pair in [[Kind.SHOP, min_shops], [Kind.TREASURE, min_treasures]]:
		var kind: int = pair[0]
		var need: int = pair[1]
		var guard := 0
		while guard < 60:
			guard += 1
			var worst: Array = _weakest(kind, kinds, parents, by_layer)
			if int(worst[0]) >= need:
				break
			var cands: Array = []
			var loose: Array = []
			for s in worst[1]:
				var layer: int = LAYER_OF[s]
				var k: int = kinds[s]
				if layer >= 1 and layer < LAST_LAYER and (k == Kind.ENEMY or k == Kind.MYSTERY):
					loose.append(s)
					if not _touches(s, kind, kinds, picked):
						cands.append(s)
			var pool2: Array = cands if not cands.is_empty() else loose
			if pool2.is_empty():
				break
			kinds[pool2[rng.randi() % pool2.size()]] = kind
	# trim: no route may pass more than max_shops Shops
	var trim_guard := 0
	while trim_guard < 60:
		trim_guard += 1
		var heavy: Array = _weakest(Kind.SHOP, kinds, parents, by_layer, true)
		if int(heavy[0]) <= max_shops:
			break
		var extra: Array = []
		for s in heavy[1]:
			if int(kinds[s]) == Kind.SHOP:
				extra.append(s)
		if extra.is_empty():
			break
		kinds[extra[rng.randi() % extra.size()]] = Kind.ENEMY
	# trim: no route may pass more than max_treasures Treasure rooms (the guaranteed treasure_layer room always stays)
	trim_guard = 0
	while trim_guard < 60:
		trim_guard += 1
		var rich: Array = _weakest(Kind.TREASURE, kinds, parents, by_layer, true)
		if int(rich[0]) <= Ascension.treasure_cap(max_treasures): # ascension 5: one treasure room per route
			break
		var surplus: Array = []
		for s in rich[1]:
			if int(kinds[s]) == Kind.TREASURE and int(LAYER_OF[s]) != treasure_layer:
				surplus.append(s)
		if surplus.is_empty():
			break
		kinds[surplus[rng.randi() % surplus.size()]] = Kind.ENEMY
	# the map must show every icon: at least one Elite and one Mystery
	if not _has_kind(kinds, Kind.ELITE):
		var c: Array = _convertible(kinds, elite_min_layer)
		if c.is_empty():
			return false
		kinds[c[rng.randi() % c.size()]] = Kind.ELITE
	if not _has_kind(kinds, Kind.MYSTERY):
		var c2: Array = _convertible(kinds, 1)
		if c2.is_empty():
			return false
		kinds[c2[rng.randi() % c2.size()]] = Kind.MYSTERY
	for pair in [[Kind.SHOP, min_shops], [Kind.TREASURE, min_treasures]]:
		if int(_weakest(int(pair[0]), kinds, parents, by_layer)[0]) < int(pair[1]):
			return false
	graph = kinds
	links = picked
	walked = []
	return true

func _add_link(picked: Array, keys: Dictionary, a: int, b: int) -> void:
	var key := a * 100 + b
	if not keys.has(key):
		keys[key] = true
		picked.append([a, b])

## Fewest nodes of `kind` on any route, plus the route that has them (slots, boss end first).
func _weakest(kind: int, kinds: Dictionary, parents: Dictionary, by_layer: Array, want_most: bool = false) -> Array:
	var best: Dictionary = {}
	for layer in LAST_LAYER + 1:
		for s in by_layer[layer]:
			var c := 1 if int(kinds[s]) == kind else 0
			if layer == 0:
				best[s] = [c, -1]
			else:
				var bp := -1
				var bc := -1 if want_most else 1000000
				for p in parents.get(s, []):
					if (int(best[p][0]) > bc) if want_most else (int(best[p][0]) < bc):
						bc = best[p][0]
						bp = p
				best[s] = [bc + c, bp]
	var end := -1
	var ec := -1 if want_most else 1000000
	for s in by_layer[LAST_LAYER]:
		if (int(best[s][0]) > ec) if want_most else (int(best[s][0]) < ec):
			ec = best[s][0]
			end = s
	var path: Array = []
	var cur := end
	while cur != -1:
		path.append(cur)
		cur = best[cur][1]
	return [ec, path]

## True when a neighbour of `s` (either side) already has this kind, so two Shops / two Treasures never sit back to back.
func _touches(s: int, kind: int, kinds: Dictionary, picked: Array) -> bool:
	for l in picked:
		if l[0] == s and kinds.get(l[1], -1) == kind:
			return true
		if l[1] == s and kinds.get(l[0], -1) == kind:
			return true
	return false

func _has_kind(kinds: Dictionary, kind: int) -> bool:
	for s in kinds.keys():
		if int(kinds[s]) == kind:
			return true
	return false

func _convertible(kinds: Dictionary, min_layer: int) -> Array:
	var out: Array = []
	for s in kinds.keys():
		if s != BOSS_SLOT and int(LAYER_OF[s]) >= min_layer and int(LAYER_OF[s]) < LAST_LAYER \
				and int(LAYER_OF[s]) != treasure_layer and int(kinds[s]) == Kind.ENEMY:
			out.append(s)
	return out

# ---------------------------------------------------------------- picking the car for a node

func _rm_get(prop: String, fallback: Variant) -> Variant:
	var rm := get_node_or_null("/root/RunManager")
	if rm == null:
		return fallback
	var v: Variant = rm.get(prop)
	return fallback if v == null else v

func _pick_from(pool: Array) -> String:
	var fresh: Array = []
	for p in pool:
		if (not no_repeat_per_run or not used_scenes.has(p)) and p != last_scene:
			fresh.append(p)
	if fresh.is_empty(): # every car of this kind was visited: allow them again (never the one we just left)
		for p in pool:
			used_scenes.erase(p)
			if p != last_scene:
				fresh.append(p)
	if fresh.is_empty():
		fresh = pool.duplicate()
	if fresh.is_empty():
		return ""
	var pick: String = fresh[randi() % fresh.size()]
	used_scenes.append(pick)
	last_scene = pick
	return pick

## Dec 24: a car is never picked twice in one run (any category; Jungle counts once even though it is an elite and an enemy). Only when
## every car of a pool has been used does that pool open up again. Off = the old behaviour is not available, cars may then repeat freely.
@export var no_repeat_per_run: bool = true
## Dec 24: endless mode ignores the three routes: enemy nodes draw from ALL enemy cars, mini boss nodes from ALL mini boss cars, mystery
## nodes from ALL mystery cars, boss nodes from ALL boss cars (any order, categories kept). Off = endless uses the old full lists only.
@export var endless_full_random: bool = true

## 0..2 = which route's lists apply (Boss Cars cleared this run); -1 = use the full lists (switch off, or endless mode).
func _route_stage() -> int:
	if not use_route_pools or Ascension.endless:
		return -1
	return clampi(int(_rm_get("boss_cars_cleared", 0)), 0, 2)

func _route_list(kind: String, full: Array) -> Array:
	var st := _route_stage()
	if st < 0:
		if Ascension.endless and endless_full_random:
			# Dec 24 endless: ignore the three routes, every car of this category from any route (jungle is both an elite and an enemy).
			var all: Array = []
			for lst in [full, route1_enemy if kind == "enemy" else (route1_elite if kind == "elite" else (route1_mystery if kind == "mystery" else route1_boss)), route2_enemy if kind == "enemy" else (route2_elite if kind == "elite" else (route2_mystery if kind == "mystery" else route2_boss)), route3_enemy if kind == "enemy" else (route3_elite if kind == "elite" else (route3_mystery if kind == "mystery" else route3_boss))]:
				for p in lst:
					if not all.has(p):
						all.append(p)
			return all
		return full
	return get("route%d_%s" % [st + 1, kind])

func _enemy_pool() -> Array:
	var pool: Array = []
	for p in _route_list("enemy", enemy_scenes):
		if ResourceLoader.exists(p) and not (bool(_rm_get("asylum_completed", false)) and p == _rm_get("asylum_first_visit_scene", "")):
			pool.append(p) # the Asylum arena leaves the Gremlin cars once it has been cleared
	return pool

func _boss_pool() -> Array:
	var pool: Array = []
	if Ascension.endless: # endless mode: every boss, the You fight included, can come up again
		for p in _route_list("boss", boss_scenes):
			if ResourceLoader.exists(p) and (p != _rm_get("asylum_return_boss_scene", "") or bool(_rm_get("asylum_completed", false))):
				pool.append(p)
		return pool
	if _route_stage() >= 0:
		for p in _route_list("boss", boss_scenes):
			if ResourceLoader.exists(p) and (p != _rm_get("asylum_return_boss_scene", "") or bool(_rm_get("asylum_completed", false))):
				pool.append(p)
		return pool
	# Dec 22: once final_boss_after_cars Boss Cars are cleared this run, the boss node is always the final boss; before that it never is.
	if final_boss_scene != "" and ResourceLoader.exists(final_boss_scene) and int(_rm_get("boss_cars_cleared", 0)) >= final_boss_after_cars:
		return [final_boss_scene]
	for p in boss_scenes:
		if p == final_boss_scene:
			continue
		if ResourceLoader.exists(p) and (p != _rm_get("asylum_return_boss_scene", "") or bool(_rm_get("asylum_completed", false))):
			pool.append(p)
	return pool

func _group_pool(group: Array) -> Array:
	var pool: Array = []
	for p in group:
		if ResourceLoader.exists(p):
			pool.append(p)
	return pool

func _roll_mystery() -> int:
	var treasure_w := 0.0 if Ascension.active(5) else mystery_treasure_chance # ascension 5: mystery nodes never become a treasure room
	var total := mystery_enemy_chance + mystery_elite_chance + mystery_shop_chance + treasure_w
	var r := randf() * maxf(total, 0.0001)
	if r < mystery_enemy_chance:
		return Kind.ENEMY
	r -= mystery_enemy_chance
	if r < mystery_elite_chance:
		return Kind.ELITE
	r -= mystery_elite_chance
	if r < mystery_shop_chance:
		return Kind.SHOP
	return Kind.TREASURE

## Ritual Room (ritual_car_1): only after the Wildgrass Car has been entered this run, once per visit, never twice in
## a row, and (ritual_room_needs_creature) only while the player still owns a creature to lay on the altar.
@export var ritual_room_enabled: bool = true
@export var ritual_room_needs_creature: bool = true
func _ritual_room_due() -> bool:
	if not ritual_room_enabled or not ResourceLoader.exists(RitualBlessing.RITUAL_SCENE) or last_scene == RitualBlessing.RITUAL_SCENE:
		return false
	if RitualBlessing.rooms_served >= RitualBlessing.wildgrass_visits:
		return false
	if not ritual_room_needs_creature:
		return true
	var relics := get_node_or_null("/root/Relics")
	var owned: Variant = relics.get("owned") if relics != null else null
	if owned is Array:
		for id in owned:
			if str(id).begins_with("creature_"):
				return true
	return false

func _scene_for(kind: int) -> String:
	mini_boss_scene = ""
	match kind:
		Kind.SHOP:
			return SHOP_SCENE
		Kind.TREASURE:
			return TREASURE_SCENE
		Kind.BOSS:
			return _pick_from(_boss_pool())
		Kind.ELITE:
			var elite := _pick_from(_group_pool(_route_list("elite", elite_scenes)))
			mini_boss_scene = elite
			return elite
		Kind.MYSTERY:
			if _ritual_room_due(): # the first Mystery node after a Wildgrass Car visit is the Ritual Room
				RitualBlessing.rooms_served += 1
				last_scene = RitualBlessing.RITUAL_SCENE
				return RitualBlessing.RITUAL_SCENE
			return _pick_from(_group_pool(_route_list("mystery", mystery_scenes)))
	return _pick_from(_enemy_pool())

# ---------------------------------------------------------------- view

func _read_image(path: String) -> Image:
	if ResourceLoader.exists(path):
		var t := load(path) as Texture2D
		if t != null:
			var im := t.get_image()
			if im != null:
				if im.is_compressed():
					im.decompress()
				return im
	return Image.load_from_file(path)

func _make_texture(path: String, crop: Rect2i, max_dim: int) -> Texture2D:
	var img := _read_image(path)
	if img == null or img.is_empty():
		return null
	if crop.size.x > 0:
		var r := crop.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		if r.size.x > 0 and r.size.y > 0:
			img = img.get_region(r)
	var s := float(max_dim) / float(maxi(img.get_width(), img.get_height()))
	if s < 1.0:
		img.resize(maxi(1, int(img.get_width() * s)), maxi(1, int(img.get_height() * s)), Image.INTERPOLATE_LANCZOS)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _build_view() -> void:
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	_world = Node2D.new()
	add_child(_world)
	var map_tex := _make_texture(MAP_PATH, Rect2i(), 4096)
	var bg := Sprite2D.new()
	bg.texture = map_tex
	bg.centered = false
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	bg.modulate = Color(map_brightness, map_brightness, map_brightness * 1.03, map_alpha)
	if map_tex != null:
		bg.scale = MAP_SIZE / map_tex.get_size()
	_world.add_child(bg)
	# Black icon backgrounds become transparent (brightness = opacity).
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment() {\n\tvec4 c = texture(TEXTURE, UV);\n\tfloat m = max(c.r, max(c.g, c.b));\n\tCOLOR = vec4(c.rgb, smoothstep(0.03, 0.3, m));\n}\n"
	_icon_mat = ShaderMaterial.new()
	_icon_mat.shader = sh
	for key in ICON_FILES.keys():
		var f: Array = ICON_FILES[key]
		_tex[key] = _make_texture(f[0], f[1], 384 if key != "train" else 640)
	_edge_layer = Node2D.new()
	_edge_layer.draw.connect(_draw_edges)
	_world.add_child(_edge_layer)
	_node_layer = Node2D.new()
	_node_layer.draw.connect(_draw_nodes)
	_world.add_child(_node_layer)
	_icons = Node2D.new()
	_world.add_child(_icons)
	for s in graph.keys():
		var kind: int = graph[s]
		var sp := Sprite2D.new()
		sp.texture = _tex.get(KIND_ICON[kind])
		sp.material = _icon_mat
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sp.position = _pos(s)
		if sp.texture != null:
			var tsz := sp.texture.get_size()
			var big := icon_size * (boss_scale if kind == Kind.BOSS else 1.0) * (1.0 if kind == Kind.BOSS else small_icon_scale)
			sp.scale = Vector2.ONE * (big / maxf(tsz.x, tsz.y))
		_icons.add_child(sp)
		_icon_of[s] = sp
	_train = Sprite2D.new()
	_train.texture = _tex.get("train")
	_train.material = _icon_mat
	_train.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if _train.texture != null:
		_train.scale = Vector2.ONE * (train_length / _train.texture.get_size().x) * small_icon_scale
		_train.offset = Vector2(0.0, -_train.texture.get_size().y * 0.28)
	_train.position = _pos(current)
	_world.add_child(_train)
	_build_legend()

func _build_legend() -> void:
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.02, 0.03, 0.05, 0.82)
	box.border_color = Color(0.85, 0.7, 0.4, 0.8)
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", box)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	panel.add_child(row)
	var entries := [["enemy", "ENEMY"], ["elite", "ELITE"], ["mystery", "MYSTERY"], ["treasure", "TREASURE"], ["shop", "SHOP"], ["boss", "BOSS"], ["train", "YOU"]]
	for e in entries:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		var tr := TextureRect.new()
		tr.texture = _tex.get(e[0])
		tr.material = _icon_mat
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(76, 44) if e[0] == "train" else Vector2(44, 44)
		item.add_child(tr)
		var lab := _make_label(e[1], 22)
		item.add_child(lab)
		row.add_child(item)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_bottom = -14
	_info = _make_label("", 34)
	add_child(_info)
	_info.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	_info.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_info.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_info.offset_bottom = -92

func _make_label(text: String, size_px: int) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 8)
	return l

func _fit() -> void:
	if _zoom < 0.0:
		_zoom = map_zoom
	_zoom = clampf(_zoom, map_zoom_min, map_zoom_max)
	var s := minf(size.x / MAP_SIZE.x, size.y / MAP_SIZE.y) * _zoom
	_world.scale = Vector2(s, s)
	if _train != null and not _fitted_once:
		_cam = _train.position
		_fitted_once = true
	_apply_cam()

func _apply_cam() -> void:
	var s := _world.scale.x
	var half := size / (2.0 * s)
	_cam.x = clampf(_cam.x, half.x, MAP_SIZE.x - half.x) if half.x * 2.0 < MAP_SIZE.x else MAP_SIZE.x * 0.5
	_cam.y = clampf(_cam.y, half.y, MAP_SIZE.y - half.y) if half.y * 2.0 < MAP_SIZE.y else MAP_SIZE.y * 0.5
	_world.position = size * 0.5 - _cam * s

## Recomputes what can be picked and which stations are still on a possible route.
func _refresh() -> void:
	_reach.clear()
	for l in links:
		if l[0] == current:
			_reach.append(l[1])
	_reach.sort_custom(func(a: int, b: int) -> bool: return _pos(a).x < _pos(b).x)
	_alive.clear()
	var todo: Array = [current]
	while not todo.is_empty():
		var s: int = todo.pop_back()
		if _alive.has(s):
			continue
		_alive[s] = true
		for l in links:
			if l[0] == s:
				todo.append(l[1])
	_sel = 0 if not _reach.is_empty() else -1
	_hover = -1
	_update_info()
	for s in _icon_of.keys():
		var sp: Sprite2D = _icon_of[s]
		var dim := 1.0
		if visited.has(s):
			dim = 0.5
		elif not _alive.has(s):
			dim = 0.4
		sp.modulate = Color(dim, dim, dim, 1.0)

func _update_info() -> void:
	var s: int = _hover if _hover >= 0 else (_reach[_sel] if _sel >= 0 and _sel < _reach.size() else -1)
	if _info == null:
		return
	_info.text = "" if s < 0 else str(KIND_NAME[graph[s]])

func _process(_delta: float) -> void:
	if _train != null and (_busy or not _free_cam):
		_cam = _cam.lerp(_train.position, clampf(cam_follow_speed * _delta, 0.0, 1.0))
	_apply_cam()
	_edge_layer.queue_redraw()
	_node_layer.queue_redraw()
	var hl: int = _hover if _hover >= 0 else (_reach[_sel] if _sel >= 0 and _sel < _reach.size() else -1)
	for s in _icon_of.keys():
		var sp: Sprite2D = _icon_of[s]
		if sp.texture == null:
			continue
		var kind: int = graph[s]
		var tsz := sp.texture.get_size()
		var big := icon_size * (boss_scale if kind == Kind.BOSS else 1.0) * (1.0 if kind == Kind.BOSS else small_icon_scale)
		var want := (big / maxf(tsz.x, tsz.y)) * (1.15 if s == hl and not _busy else 1.0)
		sp.scale = sp.scale.lerp(Vector2.ONE * want, 0.25)

# ---------------------------------------------------------------- drawing

func _edge_pts(a: int, b: int) -> PackedVector2Array:
	var key := a * 100 + b
	if _smooth_cache.has(key):
		return _smooth_cache[key]
	var pts := PackedVector2Array()
	if _edge_of.has(key):
		var flat: Array = (EDGES[_edge_of[key]] as Array)[2]
		for i in range(0, flat.size(), 2):
			pts.append(Vector2(flat[i], flat[i + 1]))
		for _it in 2: # Chaikin corner cutting: the traced polylines become smooth curves
			if pts.size() < 3:
				break
			var out := PackedVector2Array()
			out.append(pts[0])
			for i in range(pts.size() - 1):
				out.append(pts[i].lerp(pts[i + 1], 0.25))
				out.append(pts[i].lerp(pts[i + 1], 0.75))
			out.append(pts[pts.size() - 1])
			pts = out
	else:
		pts.append(_pos(a))
		pts.append(_pos(b))
	_smooth_cache[key] = pts
	return pts

func _is_walked(l: Array) -> bool:
	for w in walked:
		if w[0] == l[0] and w[1] == l[1]:
			return true
	return false

func _draw_edges() -> void:
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 4.5)
	for pass_no in 3:
		for l in links:
			var is_walked := _is_walked(l)
			var is_reach: bool = l[0] == current and _reach.has(l[1])
			var live: bool = _alive.has(l[0]) and _alive.has(l[1])
			var tier := 2 if (is_reach or is_walked) else (1 if live else 0)
			if tier != pass_no:
				continue
			var pts := _edge_pts(l[0], l[1])
			_edge_layer.draw_polyline(pts, Color(0, 0, 0, 0.6 if tier > 0 else 0.35), 16.0, true)
			if is_walked:
				_edge_layer.draw_polyline(pts, walked_color, 8.0, true)
			elif is_reach:
				_edge_layer.draw_polyline(pts, Color(reach_color, 0.25 + 0.2 * pulse), 24.0, true)
				_edge_layer.draw_polyline(pts, reach_color, 9.0, true)
			elif live:
				_edge_layer.draw_polyline(pts, edge_color, 6.0, true)
			else:
				_edge_layer.draw_polyline(pts, Color(edge_color, 0.25), 5.0, true)
	# light along every possible route from the train to each marked station
	for m in _marked.keys():
		var fwd := {current: true}
		var back := {m: true}
		var grew := true
		while grew:
			grew = false
			for l in links:
				if fwd.has(l[0]) and not fwd.has(l[1]):
					fwd[l[1]] = true
					grew = true
				if back.has(l[1]) and not back.has(l[0]):
					back[l[0]] = true
					grew = true
		if not fwd.has(m):
			continue
		for l in links:
			if fwd.has(l[0]) and back.has(l[1]):
				var lp := _edge_pts(l[0], l[1])
				_edge_layer.draw_polyline(lp, Color(mark_color, path_light_alpha * (0.6 + 0.4 * pulse)), path_light_width, true)
				_edge_layer.draw_polyline(lp, Color(mark_color.lerp(Color.WHITE, 0.4), minf(1.0, path_light_alpha + 0.4)), path_light_width * 0.3, true)
	# the start station (Terminal Zero)
	var sp := _pos(START_SLOT)
	_edge_layer.draw_circle(sp, 20.0, Color(0, 0, 0, 0.7))
	_edge_layer.draw_arc(sp, 20.0, 0.0, TAU, 32, walked_color, 5.0, true)

func _draw_nodes() -> void:
	if _train != null:
		_node_layer.draw_circle(_train.position, _circle_r(Kind.ENEMY), Color(0, 0, 0, train_circle_alpha * circle_fade))
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 4.5)
	var hl: int = _hover if _hover >= 0 else (_reach[_sel] if _sel >= 0 and _sel < _reach.size() else -1)
	for s in graph.keys():
		var kind: int = graph[s]
		var p := _pos(s)
		var r := _circle_r(kind)
		var col: Color = KIND_COLOR[kind]
		var is_reach := _reach.has(s)
		var done := visited.has(s)
		var dim := 1.0 if (_alive.has(s) or done) else 0.4
		if _marked.has(s):
			_node_layer.draw_arc(p, r + 9.0, 0.0, TAU, 56, Color(mark_color, 0.25), 14.0, true)
			_node_layer.draw_arc(p, r + 9.0, 0.0, TAU, 56, mark_color, 6.0, true)
		_node_layer.draw_circle(p, r + 7.0, Color(0, 0, 0, (0.55 * dim + 0.1) * circle_fade))
		_node_layer.draw_circle(p, r, Color(0.03, 0.045, 0.07, 0.93 * circle_fade))
		var ring := Color(col.r * dim, col.g * dim, col.b * dim, 1.0)
		if done:
			ring = walked_color
		_node_layer.draw_arc(p, r, 0.0, TAU, 56, ring, 6.0, true)
		if is_reach and not _busy:
			_node_layer.draw_arc(p, r + 12.0 + pulse * 9.0, 0.0, TAU, 56, Color(col, 0.35 + 0.45 * pulse), 5.0, true)
			if s == hl:
				_node_layer.draw_arc(p, r + 6.0, 0.0, TAU, 56, Color.WHITE, 5.0, true)

# ---------------------------------------------------------------- input and travel

func _circle_r(kind: int) -> float:
	return icon_size * (boss_scale if kind == Kind.BOSS else small_icon_scale) * 0.5 * circle_padding


func _any_slot_at_mouse() -> int:
	var m := _world.get_local_mouse_position()
	for s in graph.keys():
		var kind: int = graph[s]
		if m.distance_to(_pos(s)) <= _circle_r(kind) * 1.15:
			return s
	return -1

func _slot_at_mouse() -> int:
	var m := _world.get_local_mouse_position()
	for s in _reach:
		var kind: int = graph[s]
		var r := _circle_r(kind) * 1.15
		if m.distance_to(_pos(s)) <= r:
			return s
	return -1

func _input(event: InputEvent) -> void:
	# right-click: hold + drag pans the map; a quick right-click on a node marks / unmarks it
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			_rmb_down = true
			_rmb_moved = 0.0
		else:
			_rmb_down = false
			if _rmb_moved < drag_click_threshold:
				var n := _any_slot_at_mouse()
				if n >= 0:
					if _marked.has(n):
						_marked.erase(n)
					else:
						_marked[n] = true
		return
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		var base := minf(size.x / MAP_SIZE.x, size.y / MAP_SIZE.y)
		var s_old := _world.scale.x
		_zoom = clampf(_zoom * (zoom_step if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / zoom_step), map_zoom_min, map_zoom_max)
		var s_new := base * _zoom
		var mp: Vector2 = event.position
		var anchor := (mp - _world.position) / s_old
		_world.scale = Vector2(s_new, s_new)
		_cam = anchor - (mp - size * 0.5) / s_new
		if not _busy:
			_free_cam = true
		_apply_cam()
		return
	if event is InputEventMouseMotion and _rmb_down:
		_rmb_moved += (event.relative as Vector2).length()
		if _rmb_moved >= drag_click_threshold and not _busy:
			_free_cam = true
			_cam -= (event.relative as Vector2) / _world.scale.x
		return
	if _busy:
		return
	if event is InputEventMouseMotion:
		var h := _slot_at_mouse()
		if h != _hover:
			_hover = h
			if h >= 0:
				_sel = _reach.find(h)
			_update_info()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var s := _slot_at_mouse()
		if s >= 0:
			_go(s)
	elif not _reach.is_empty():
		if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up"):
			_hover = -1
			_sel = (_sel - 1 + _reach.size()) % _reach.size()
			_update_info()
		elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down"):
			_hover = -1
			_sel = (_sel + 1) % _reach.size()
			_update_info()
		elif event.is_action_pressed("ui_accept"):
			var s2: int = _hover if _hover >= 0 else _reach[maxi(_sel, 0)]
			_go(s2)

func _go(slot: int) -> void:
	_busy = true
	_free_cam = false
	_hover = -1
	var kind: int = graph[slot]
	var shown_kind := kind
	var scene := _scene_for(shown_kind)
	if kind == Kind.SHOP and shop_choice_enabled and ResourceLoader.exists(ARMORY_SCENE):
		scene = await _choose_shop() # General Store or Armory ("" = backed out)
		if scene == "":
			_busy = false
			_update_info()
			return
	if scene == "":
		scene = _pick_from(_enemy_pool())
	last_scene = scene
	# drive along the track
	_trav_pts = _edge_pts(current, slot)
	_trav_cum = PackedFloat32Array([0.0])
	for i in range(1, _trav_pts.size()):
		_trav_cum.append(_trav_cum[i - 1] + _trav_pts[i].distance_to(_trav_pts[i - 1]))
	var total := _trav_cum[_trav_cum.size() - 1]
	var dur := clampf(total / train_speed, min_travel_time, max_travel_time)
	var tw := create_tween()
	tw.tween_method(_set_train.bind(total), 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	walked.append([current, slot])
	current = slot
	visited[slot] = true
	_refresh()
	if _info != null:
		_info.text = str(KIND_NAME[kind])
	await get_tree().create_timer(arrive_pause).timeout
	var rm := get_node_or_null("/root/RunManager")
	if rm != null and rm.has_method("enter_route_car") and bool(rm.call("enter_route_car", scene)):
		return
	get_tree().change_scene_to_file(scene)

## Popup over the map: "General Store", "Armory" or "Magic Shop" (or Back). Returns the chosen shop scene, "" when backed out.
func _choose_shop() -> String:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, shop_choice_dim)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var panel := PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.03, 0.05, 0.08, 0.96)
	psb.border_color = reach_color
	psb.set_border_width_all(3)
	psb.set_corner_radius_all(10)
	psb.set_content_margin_all(28.0)
	psb.shadow_color = Color(reach_color.r, reach_color.g, reach_color.b, 0.35)
	psb.shadow_size = 18
	panel.add_theme_stylebox_override("panel", psb)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 22)
	panel.add_child(col)
	var title := _make_label(shop_choice_title, 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	col.add_child(row)
	var first: Button = null
	var opts: Array = [[shop_choice_general_label, SHOP_SCENE, shop_choice_general_color, shop_choice_button_size, 30], [shop_choice_armory_label, ARMORY_SCENE, shop_choice_armory_color, shop_choice_button_size, 30]]
	if ResourceLoader.exists(MAGIC_SCENE):
		opts.append([shop_choice_magic_label, MAGIC_SCENE, shop_choice_magic_color, shop_choice_button_size, 30])
	opts.append([shop_choice_back_label, "", Color(0.7, 0.75, 0.8), Vector2(0.0, 44.0), 20])
	for opt in opts:
		var b := Button.new()
		b.text = str(opt[0])
		b.custom_minimum_size = opt[3]
		var c: Color = opt[2]
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(c.r, c.g, c.b, 0.12 if st == "normal" else 0.3)
			sb.border_color = c if st != "normal" else Color(c.r, c.g, c.b, 0.6)
			sb.set_border_width_all(3 if st != "normal" else 2)
			sb.set_corner_radius_all(8)
			b.add_theme_stylebox_override(st, sb)
		if _font != null:
			b.add_theme_font_override("font", _font)
		b.add_theme_font_size_override("font_size", int(opt[4]))
		for fc in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			b.add_theme_color_override(fc, c.lightened(0.35))
		b.add_theme_color_override("font_outline_color", Color.BLACK)
		b.add_theme_constant_override("outline_size", 6)
		b.pressed.connect(func() -> void: _shop_picked.emit(str(opt[1])))
		if str(opt[1]) == "":
			col.add_child(b)
		else:
			row.add_child(b)
			if first == null:
				first = b
	first.grab_focus.call_deferred()
	var picked: String = await _shop_picked
	dim.queue_free()
	return picked

func _point_at(dist: float) -> Vector2:
	var total := _trav_cum[_trav_cum.size() - 1]
	dist = clampf(dist, 0.0, total)
	for i in range(1, _trav_cum.size()):
		if dist <= _trav_cum[i]:
			var seg := _trav_cum[i] - _trav_cum[i - 1]
			var f := 0.0 if seg <= 0.0001 else (dist - _trav_cum[i - 1]) / seg
			return _trav_pts[i - 1].lerp(_trav_pts[i], f)
	return _trav_pts[_trav_pts.size() - 1]

func _set_train(t: float, total: float) -> void:
	var d := t * total
	_train.position = _point_at(d)
	var dir := _point_at(d + 30.0) - _point_at(d - 30.0)
	if dir.length() > 0.01:
		var ang := dir.angle()
		if absf(ang) > PI * 0.5:
			_train.flip_h = true
			_train.rotation = ang + PI
		else:
			_train.flip_h = false
			_train.rotation = ang
