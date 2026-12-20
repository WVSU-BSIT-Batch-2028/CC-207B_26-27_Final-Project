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
