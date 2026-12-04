import { parseTimetable, type Word } from "./timetableParser";

const word = (text: string, x: number, y: number): Word => [text, x, y, x + 20, y + 12];

it("reads multiple meetings with a wrapped classroom from the registrar table", () => {
  const { subjects, warnings } = parseTimetable([
    word("Description", 100, 10), word("Lec", 310, 10), word("Schedule", 440, 10),
    word("CHEM 272", 50, 40), word("Biochemistry II", 100, 40),
    word("T 10:00AM-12:00PM RH 203/TH 10:00AM-01:00PM RH", 424, 40),
    word("203", 424, 55),
  ]);
  expect(subjects).toEqual([{
    code: "CHEM 272", title: "Biochemistry II",
    m: [[2, "10 AM", "12 PM", "RH 203"], [4, "10 AM", "1 PM", "RH 203"]],
  }]);
  expect(warnings).toEqual([]);
});

it("expands slash-separated weekdays sharing the same time and separate room column", () => {
  const { subjects } = parseTimetable([
    word("Subject", 20, 10), word("Lec", 300, 10), word("Schedule", 410, 10),
    word("Room", 650, 10), word("Faculty", 760, 10),
    word("DM 228", 20, 35), word("Oral Pathology 2", 130, 35),
    word("T/TH | 02:00PM-03:30PM", 400, 35), word("AB 109", 629, 35),
  ]);
  expect(subjects[0]?.m).toEqual([[2, "2 PM", "3:30 PM", "AB 109"], [4, "2 PM", "3:30 PM", "AB 109"]]);
});

// Certificate of Registration photo (OCR word boxes): centered headers over left-aligned cells, a dash box
// that sits off the row baseline, and a room column followed by the instructor.
it("reads a Certificate of Registration table with Code, Days, Time and Room columns", () => {
  const ocrWords: Word[] = [
  ["WEST", 40, 70, 136, 95],
  ["VISAYAS", 145, 70, 284, 95],
  ["STATE", 296, 70, 398, 95],
  ["UNIVERSITY", 411, 70, 608, 95],
  ["—", 617, 84, 651, 88],
  ["CERTIFICATE", 661, 70, 877, 95],
  ["OF", 888, 70, 932, 95],
  ["REGISTRATION", 945, 70, 1190, 95],
  ["(sample)", 1203, 70, 1337, 102],
  ["Student:", 41, 117, 119, 134],
  ["TEST", 127, 117, 181, 134],
  ["STUDENT", 188, 117, 289, 134],
  ["-", 298, 124, 300, 127],
  ["2nd", 309, 117, 343, 134],
  ["Sem", 352, 117, 394, 134],
  ["AY", 400, 117, 427, 133],
  ["2026-2027", 433, 117, 536, 134],
  ["-", 545, 124, 547, 127],
  ["BSIT", 557, 117, 603, 134],
  ["3A", 611, 117, 636, 134],
  ["Code", 83, 174, 141, 192],
  ["Subject", 348, 174, 432, 197],
  ["Days", 624, 174, 678, 197],
  ["Time", 847, 174, 900, 192],
  ["Room", 1084, 174, 1148, 192],
  ["Instructor", 1271, 174, 1380, 192],
  ["CC", 53, 223, 84, 240],
  ["207", 92, 223, 130, 240],
  ["Applications", 194, 223, 319, 245],
  ["Development", 328, 223, 464, 244],
  ["MW", 608, 223, 648, 240],
  ["8:00", 717, 223, 761, 240],
  ["AM", 767, 223, 800, 240],
  ["-", 809, 232, 816, 235],
  ["9:30", 823, 223, 868, 240],
  ["AM", 873, 223, 907, 240],
  ["ICT", 1055, 223, 1090, 240],
  ["201", 1097, 223, 1132, 240],
  ["DEMO", 1202, 223, 1270, 240],
  ["PROF.", 1278, 223, 1344, 240],
  ["A", 1351, 223, 1367, 240],
  ["IT311", 53, 271, 112, 288],
  ["Networking", 195, 271, 310, 293],
  ["2", 318, 271, 330, 288],
  ["TTh", 607, 271, 647, 288],
  ["10:00", 719, 271, 774, 288],
  ["AM", 780, 271, 814, 288],
  ["-", 822, 280, 829, 283],
  ["11:30", 838, 271, 892, 288],
  ["AM", 898, 271, 932, 288],
  ["QH", 1054, 271, 1104, 289],
  ["1", 1092, 267, 1106, 299],
  ["DEMO", 1202, 271, 1270, 288],
  ["PROF.", 1278, 271, 1344, 288],
  ["B", 1354, 271, 1367, 288],
  ["GE", 53, 319, 85, 337],
  ["104", 94, 319, 130, 337],
  ["Ethics", 196, 319, 257, 337],
  ["F", 608, 319, 620, 336],
  ["1:00", 719, 319, 761, 337],
  ["PM", 770, 319, 802, 337],
  ["-", 810, 328, 817, 332],
  ["4:00", 824, 319, 869, 337],
  ["PM", 877, 319, 910, 337],
  ["RB", 1055, 319, 1104, 337],
  ["6", 1089, 315, 1106, 348],
  ["DEMO", 1202, 319, 1270, 337],
  ["PROF.", 1278, 319, 1344, 337],
  ["C", 1353, 319, 1368, 337],
  ];
  const { subjects, warnings } = parseTimetable(ocrWords);
  expect(subjects.map(subject => [subject.code, subject.m.length])).toEqual([["CC 207", 2], ["IT 311", 2], ["GE 104", 1]]);
  expect(subjects.flatMap(subject => subject.m.map(meeting => meeting[3]))).toEqual(["ICT 201", "ICT 201", "QH 1", "QH 1", "RB 6"]);
  expect(warnings).toEqual([]);
});
