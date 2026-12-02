-- Building descriptions for students. Run in the Supabase SQL Editor when ready.
-- Only fills descriptions that are still empty, and does not change any status.
-- Buildings that are verified will show these descriptions to students as soon as this runs.
--
-- Sources (public web search, December 2026; not checked against WVSU records):
--   Quezon Hall: wvsu.edu.ph/?p=3517; manilatimes.net (29 Nov 2024); mb.com.ph (7 Jan 2025)
--   College of Law: dpwh.gov.ph/DPWH/news/33162; imtnews.ph (marcos-leads-inauguration-of-wvsu-college-of-law-building)
--   College of Dentistry: wvsu.edu.ph/units/college-of-dentistry/; wvsu.edu.ph/?p=28326
--   College of Medicine: wvsu.edu.ph/?p=4119; dailyguardian.com.ph (WVSU College of Medicine golden anniversary)
--   Center for Foreign Languages: wvsu.edu.ph/academics/units/center-of-foreign-languages/
--   Hometel: wvsu.edu.ph/alumniaffairs (Alumni Entitlement); wvsu.edu.ph/?p=30678
--   CICT, Administration, Quezon Hall (floors), Student's Center: the app's own data (mobile/assets/wf/wayfinder.json)

update public.places set description = 'Heritage building restored and reopened in November 2024. Has 24 classrooms, faculty rooms and offices.' where id = 'bldg-quezon-hall' and (description is null or description = '');
update public.places set description = 'Twin four-storey building for the College of Law, designed to match Quezon Hall''s façade.' where id = 'bldg-college-of-law' and (description is null or description = '');
update public.places set description = 'Home of the College of Dentistry, with dental chairs and digital panoramic X-ray machines.' where id = 'bldg-college-of-dentistry' and (description is null or description = '');
update public.places set description = 'Two-storey Roxas Hall, home of the College of Medicine.' where id = 'bldg-college-of-medicine-roxas-hall' and (description is null or description = '');
update public.places set description = 'Language courses in English, Japanese, Chinese, Korean, German, Spanish, Italian and French. Hosts the King Sejong Institute Iloilo.' where id = 'bldg-center-for-foreign-languages' and (description is null or description = '');
update public.places set description = 'College of Information and Communications Technology. ICT rooms on Floors 1–3.' where id = 'bldg-cict-building' and (description is null or description = '');
update public.places set description = 'Registrar, admissions, payments, finance and the President’s office.' where id = 'bldg-administration' and (description is null or description = '');
update public.places set description = 'Student services and student government: clinic, guidance, USC, OSA, CAS-SC and the sports office.' where id = 'bldg-hometel' and (description is null or description = '');

-- Buildings without their own published details: the college that uses them.
-- New Academic Building: managed by the College of Education (team statement, not a web source).
update public.places set description = 'Managed by the College of Education. The college traces its roots to a teacher-training branch of the Philippine Normal School in 1902, became West Visayas State College in 1965 and West Visayas State University in 1986, and was named a CHED Center of Excellence in Teacher Education in 1995. It offers early childhood, elementary and secondary education, special needs education, and graduate programs.' where id = 'bldg-new-academic-building' and (description is null or description = '');
update public.places set description = 'College of Nursing. Offers the Bachelor of Science in Nursing and Master of Arts in Nursing. The college dates to 1977 and was recognised by CHED in 2019 as a Center of Development in Nursing Education.' where id = 'bldg-college-of-nursing' and (description is null or description = '');
update public.places set description = 'College of Communication. Began as a division of mass communications in June 1980 and became a college in April 2013.' where id = 'bldg-college-of-communication' and (description is null or description = '');
update public.places set description = 'College of Business and Management. Formed from the Institute of Management in 2010. Offers undergraduate and master''s programs in business, tourism, hospitality and cooperatives management.' where id = 'bldg-college-of-business-and-management' and (description is null or description = '');
update public.places set description = 'College of Physical Education, Sports, Culture, Arts and Recreation (PESCAR). Started in 1987 as the Sports, Amateur Athletics and Cultural Arts Center and became a college in 2000.' where id = 'bldg-cop-building' and (description is null or description = '');
update public.places set description = 'WVSU Multi-Purpose Cooperative. A cooperative landmark was unveiled on the cooperative''s 45th anniversary.' where id = 'bldg-coop-building' and (description is null or description = '');
update public.places set description = 'Annex of the College of Medicine, part of the college''s expansion to increase its teaching capacity.' where id in ('bldg-college-of-medicine-annex-3', 'bldg-com-sdg-rooms', 'bldg-psfw-building-college-of-medicine-annex-1') and (description is null or description = '');
