BEGIN;

-- Remove prior run of the defense demo only (deterministic UUID prefixes).
DELETE FROM private.file_integrity_scan_results WHERE scan_id::text LIKE 'db000000-%' OR result_id::text LIKE 'dc000000-%';
DELETE FROM private.file_integrity_scans WHERE scan_id::text LIKE 'db000000-%';
DELETE FROM private.file_ledger WHERE block_id::text LIKE 'da000000-%';
DELETE FROM private.file_dek WHERE dek_id::text LIKE 'dd000000-%';
DELETE FROM private.file_metadata WHERE file_id::text LIKE 'd9000000-%';
DELETE FROM private.invoice_payments WHERE payment_id::text LIKE 'd6000000-%';
DELETE FROM private.invoice_line_items WHERE line_item_id::text LIKE 'd5000000-%';
DELETE FROM private.invoices WHERE invoice_id::text LIKE 'd4000000-%';
DELETE FROM private.application_tasks WHERE task_id::text LIKE 'd3000000-%';
DELETE FROM private.notifications WHERE id::text LIKE 'd7000000-%';
DELETE FROM private.audit_logs WHERE log_id::text LIKE 'd8000000-%';
DELETE FROM private.ip_applications WHERE application_id::text LIKE 'd2000000-%';
DELETE FROM private.client_profiles WHERE client_id::text LIKE 'd1000000-%';

INSERT INTO private.client_profiles (
  client_id, is_individual, first_name, last_name, middle_name, email, mobile_number,
  nationality, company_name, company_address, tin, business_style, registered_address,
  is_archived, archived_at, created_at, updated_at
) VALUES
('d1000000-0000-4000-8000-000000000001', false, 'Ramon', 'Dela Cruz', 'Santos', 'ramon.delacruz@demo.dmvipconsulting.com', '+63 917 555 0101', 'Filipino', 'Bayanihan Robotics Corp.', 'Unit 1204, One Global Place, BGC, Taguig City', '004-123-456-000', 'Corporation', 'Unit 1204, One Global Place, BGC, Taguig City', false, NULL, now() - interval '210 days', now() - interval '12 days'),
('d1000000-0000-4000-8000-000000000002', false, 'Lourdes', 'Bautista', 'Mendoza', 'lourdes.bautista@demo.dmvipconsulting.com', '+63 918 555 0102', 'Filipino', 'Mabuhay AgriTech Inc.', 'Km 42, Los Baños, Laguna', '005-234-567-000', 'Corporation', 'Km 42, Los Baños, Laguna', false, NULL, now() - interval '190 days', now() - interval '20 days'),
('d1000000-0000-4000-8000-000000000003', false, 'Daniel', 'Lim', 'Tan', 'daniel.lim@demo.dmvipconsulting.com', '+63 919 555 0103', 'Filipino', 'Skyline Logistics PH', 'Pier 4, North Harbor, Manila', '006-345-678-000', 'Corporation', 'Pier 4, North Harbor, Manila', false, NULL, now() - interval '170 days', now() - interval '18 days'),
('d1000000-0000-4000-8000-000000000004', false, 'Maria Elena', 'Gullas', 'Reyes', 'elena.gullas@demo.dmvipconsulting.com', '+63 920 555 0104', 'Filipino', 'Cebu Pacific Foods Manufacturing', 'Mactan Economic Zone, Lapu-Lapu City, Cebu', '007-456-789-000', 'Corporation', 'Mactan Economic Zone, Lapu-Lapu City, Cebu', false, NULL, now() - interval '150 days', now() - interval '15 days'),
('d1000000-0000-4000-8000-000000000005', false, 'Paolo', 'Reyes', 'Garcia', 'paolo.reyes@demo.dmvipconsulting.com', '+63 921 555 0105', 'Filipino', 'Lakbay Digital Media', 'Ortigas Center, Pasig City', '008-567-890-000', 'Corporation', 'Ortigas Center, Pasig City', false, NULL, now() - interval '130 days', now() - interval '10 days'),
('d1000000-0000-4000-8000-000000000006', false, 'Sofia', 'Hernandez', 'Cruz', 'sofia.hernandez@demo.dmvipconsulting.com', '+63 922 555 0106', 'Filipino', 'Aurora Solar Solutions', 'Clark Freeport Zone, Pampanga', '009-678-901-000', 'Corporation', 'Clark Freeport Zone, Pampanga', false, NULL, now() - interval '110 days', now() - interval '9 days'),
('d1000000-0000-4000-8000-000000000007', false, 'Miguel Antonio', 'Tan', 'Chua', 'miguel.tan@demo.dmvipconsulting.com', '+63 923 555 0107', 'Filipino', 'Manila Bay Brewing Co.', 'Mandaluyong City', '010-789-012-000', 'Corporation', 'Mandaluyong City', false, NULL, now() - interval '90 days', now() - interval '6 days'),
('d1000000-0000-4000-8000-000000000008', true, 'Maria Clara', 'Santos', 'Dizon', 'maria.santos@demo.dmvipconsulting.com', '+63 917 555 0108', 'Filipino', NULL, NULL, '123-456-789-000', NULL, 'Quezon City', false, NULL, now() - interval '240 days', now() - interval '30 days'),
('d1000000-0000-4000-8000-000000000009', true, 'Kenji', 'Tanaka', NULL, 'kenji.tanaka@demo.dmvipconsulting.com', '+63 917 555 0109', 'Japanese', NULL, NULL, '234-567-890-000', NULL, 'Makati City', false, NULL, now() - interval '160 days', now() - interval '8 days'),
('d1000000-0000-4000-8000-000000000010', true, 'Aisha', 'Rahman', NULL, 'aisha.rahman@demo.dmvipconsulting.com', '+63 917 555 0110', 'Malaysian', NULL, NULL, '345-678-901-000', NULL, 'Makati City', false, NULL, now() - interval '120 days', now() - interval '9 days'),
('d1000000-0000-4000-8000-000000000011', true, 'Elena Viktoria', 'Muller', NULL, 'elena.muller@demo.dmvipconsulting.com', '+63 917 555 0111', 'German', NULL, NULL, '456-789-012-000', NULL, 'Cebu City', false, NULL, now() - interval '75 days', now() - interval '7 days'),
('d1000000-0000-4000-8000-000000000012', false, 'Harold', 'Chen', 'Lim', 'harold.chen@demo.dmvipconsulting.com', '+65 8123 4567', 'Singaporean', 'Pacific Traders Co. Ltd.', 'Raffles Place, Singapore', '011-890-123-000', 'Corporation', 'Raffles Place, Singapore', true, now() - interval '12 days', now() - interval '300 days', now() - interval '12 days');

INSERT INTO private.ip_applications (
  application_id, application_number, client_id, title_of_invention, type_of_invention_id,
  pre_protection_status_id, type_of_office_action_id, status, filling_date, ipophil_link,
  fees, deadline, mailing_date, publication_date, inventor_names, contact_details,
  link_to_folder, remarks, team_assigned, is_archived, archived_at, created_at, updated_at,
  last_modified_by
) VALUES
('d2000000-0000-4000-8000-000000000101', '1-2026-000101', 'd1000000-0000-4000-8000-000000000001', 'Autonomous Warehouse Inventory Drone with Vision-Based Shelf Mapping', 1, 5, 6, 'Examination', CURRENT_DATE - 120, NULL, 65000, date_trunc('week', CURRENT_DATE)::date, CURRENT_DATE - 20, NULL, '["Ramon Dela Cruz", "Angela Mercado"]'::jsonb, '["ramon.delacruz@demo.dmvipconsulting.com", "+63 917 555 0101"]'::jsonb, NULL, 'Substantive examination report received; response due this week.', 'Patent Team', false, NULL, now() - interval '150 days', now() - interval '20 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102'),
('d2000000-0000-4000-8000-000000000102', '2-2026-000201', 'd1000000-0000-4000-8000-000000000001', 'Modular Robotic Arm Calibration Jig', 2, 7, NULL, 'Filing', CURRENT_DATE - 8, NULL, 28000, CURRENT_DATE + 30, NULL, NULL, '["Ramon Dela Cruz"]'::jsonb, '["ramon.delacruz@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Filing receipt received; awaiting formality examination.', 'Patent Team', false, NULL, now() - interval '35 days', now() - interval '8 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102'),
('d2000000-0000-4000-8000-000000000103', '5-2026-000501', 'd1000000-0000-4000-8000-000000000001', 'Bayanihan Warehouse OS Inventory Module v3.2', 5, 5, NULL, 'Publication', CURRENT_DATE - 70, NULL, 18000, CURRENT_DATE + 60, NULL, CURRENT_DATE - 10, '["Ramon Dela Cruz", "Paolo Reyes"]'::jsonb, '["ramon.delacruz@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Published in the IPOPHL e-Gazette; monitoring for opposition.', 'System Admin', false, NULL, now() - interval '100 days', now() - interval '10 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f'),
('d2000000-0000-4000-8000-000000000104', NULL, 'd1000000-0000-4000-8000-000000000001', 'Swarm Coordination Protocol for Agricultural Drones', 1, 1, NULL, 'Client Intake', NULL, NULL, 55000, NULL, NULL, NULL, '["Ramon Dela Cruz", "Angela Mercado"]'::jsonb, '["ramon.delacruz@demo.dmvipconsulting.com", "+63 917 555 0101"]'::jsonb, NULL, 'New engagement; awaiting full technical disclosure from client.', 'Patent Team', false, NULL, now() - interval '5 days', now() - interval '1 day', '5efc6e98-09ae-4ad9-9030-8b8920c3424f'),
('d2000000-0000-4000-8000-000000000105', '1-2026-000105', 'd1000000-0000-4000-8000-000000000002', 'AI-Assisted Rice Leaf Disease Detection Using Multispectral Imaging', 1, 5, NULL, 'Grant', CURRENT_DATE - 210, NULL, 72000, NULL, NULL, CURRENT_DATE - 120, '["Lourdes Bautista", "Dr. Ernesto Villanueva"]'::jsonb, '["lourdes.bautista@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Letters patent issued. Client advised on annuity schedule.', 'Patent Team', false, NULL, now() - interval '240 days', now() - interval '120 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102'),
('d2000000-0000-4000-8000-000000000106', '2-2026-000206', 'd1000000-0000-4000-8000-000000000002', 'Solar-Powered Portable Soil Moisture Probe', 2, 5, 7, 'Examination', CURRENT_DATE - 95, NULL, 32000, CURRENT_DATE + 21, CURRENT_DATE - 12, NULL, '["Lourdes Bautista", "Engr. Carlo Aquino"]'::jsonb, '["lourdes.bautista@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Subsequent substantive examination report under review.', 'Patent Team', false, NULL, now() - interval '120 days', now() - interval '12 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102'),
('d2000000-0000-4000-8000-000000000108', '1-2026-000108', 'd1000000-0000-4000-8000-000000000002', 'Biodegradable Seedling Tray from Coconut Coir', 1, 5, NULL, 'Completed', CURRENT_DATE - 320, NULL, 48000, NULL, NULL, CURRENT_DATE - 200, '["Lourdes Bautista"]'::jsonb, '["lourdes.bautista@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Registration completed and certificate released to client.', 'Patent Team', false, NULL, now() - interval '350 days', now() - interval '200 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102'),
('d2000000-0000-4000-8000-000000000109', '4-2026-000409', 'd1000000-0000-4000-8000-000000000002', 'MABUHAY AGRI', 4, 5, NULL, 'Grant', CURRENT_DATE - 165, NULL, 24000, NULL, NULL, CURRENT_DATE - 90, '["Lourdes Bautista"]'::jsonb, '["lourdes.bautista@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Certificate of registration issued for Class 31 goods.', 'TM Team', false, NULL, now() - interval '200 days', now() - interval '90 days', '416728bb-dccc-4ed7-8b75-b8866b21d3cc'),
('d2000000-0000-4000-8000-000000000110', '1-2026-000110', 'd1000000-0000-4000-8000-000000000003', 'Real-Time Cold Chain Monitoring System for Reefer Containers', 1, 5, 6, 'Examination', CURRENT_DATE - 110, NULL, 68000, date_trunc('week', CURRENT_DATE)::date + 2, CURRENT_DATE - 25, NULL, '["Daniel Lim", "Engr. Patricia Co"]'::jsonb, '["daniel.lim@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Response to substantive examination report in preparation.', 'Patent Team', false, NULL, now() - interval '140 days', now() - interval '25 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102'),
('d2000000-0000-4000-8000-000000000111', '2-2026-000211', 'd1000000-0000-4000-8000-000000000003', 'Stackable Cargo Pallet with Integrated Tie-Down Rails', 2, 7, NULL, 'Filing', CURRENT_DATE - 15, NULL, 26000, CURRENT_DATE + 45, NULL, NULL, '["Daniel Lim"]'::jsonb, '["daniel.lim@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Application filed; awaiting acknowledgement of filing date.', 'Patent Team', false, NULL, now() - interval '50 days', now() - interval '15 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102'),
('d2000000-0000-4000-8000-000000000112', '3-2026-000312', 'd1000000-0000-4000-8000-000000000003', 'Modular Parcel Sorting Chute', 3, 1, NULL, 'Client Intake', NULL, NULL, 20000, date_trunc('week', CURRENT_DATE)::date + 6, NULL, NULL, '["Daniel Lim", "Paolo Reyes"]'::jsonb, '["daniel.lim@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Awaiting orthographic drawings and priority documents.', 'System Admin', false, NULL, now() - interval '9 days', now() - interval '2 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f'),
('d2000000-0000-4000-8000-000000000113', '5-2026-000513', 'd1000000-0000-4000-8000-000000000003', 'Skyline Route Optimization Engine', 5, 5, NULL, 'Publication', CURRENT_DATE - 60, NULL, 15000, CURRENT_DATE + 55, NULL, CURRENT_DATE - 5, '["Daniel Lim", "Paolo Reyes"]'::jsonb, '["daniel.lim@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Deposited and published; certificate processing underway.', 'System Admin', false, NULL, now() - interval '90 days', now() - interval '5 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f'),
('d2000000-0000-4000-8000-000000000114', '4-2026-000414', 'd1000000-0000-4000-8000-000000000004', 'CEBU PACIFIC FOODS', 4, 5, 2, 'Examination', CURRENT_DATE - 100, NULL, 24000, CURRENT_DATE - 3, CURRENT_DATE - 30, NULL, '["Maria Elena Gullas"]'::jsonb, '["elena.gullas@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Registrability report received; client reviewing proposed amendments.', 'TM Team', false, NULL, now() - interval '110 days', now() - interval '30 days', '416728bb-dccc-4ed7-8b75-b8866b21d3cc'),
('d2000000-0000-4000-8000-000000000116', '1-2026-000116', 'd1000000-0000-4000-8000-000000000004', 'Vacuum-Fried Banana Chip Production Process', 1, 7, NULL, 'Filing', CURRENT_DATE - 20, NULL, 58000, date_trunc('week', CURRENT_DATE)::date + 4, NULL, NULL, '["Maria Elena Gullas", "Engr. Ramon Uy"]'::jsonb, '["elena.gullas@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Complete specification filed; awaiting formality examination.', 'Patent Team', false, NULL, now() - interval '45 days', now() - interval '20 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102'),
('d2000000-0000-4000-8000-000000000118', '5-2026-000518', 'd1000000-0000-4000-8000-000000000005', 'Lakbay Travel Booking Platform v2.0', 5, 5, NULL, 'Grant', CURRENT_DATE - 155, NULL, 16000, NULL, NULL, CURRENT_DATE - 100, '["Paolo Reyes", "Ana Villamor"]'::jsonb, '["paolo.reyes@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Certificate of copyright registration issued.', 'System Admin', false, NULL, now() - interval '200 days', now() - interval '100 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f'),
('d2000000-0000-4000-8000-000000000119', '5-2026-000519', 'd1000000-0000-4000-8000-000000000005', 'Kalinaw: Original Meditation Soundtrack', 5, 5, NULL, 'Filing', CURRENT_DATE - 12, NULL, 12000, CURRENT_DATE + 40, NULL, NULL, '["Paolo Reyes", "Ana Villamor"]'::jsonb, '["paolo.reyes@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Audio files and deed of assignment submitted.', 'System Admin', false, NULL, now() - interval '30 days', now() - interval '12 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f'),
('d2000000-0000-4000-8000-000000000120', '4-2026-000420', 'd1000000-0000-4000-8000-000000000005', 'LAKBAY', 4, 5, 3, 'Examination', CURRENT_DATE - 85, NULL, 20000, CURRENT_DATE + 35, CURRENT_DATE - 14, NULL, '["Paolo Reyes"]'::jsonb, '["paolo.reyes@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Formality examination report requires specimen clarification.', 'TM Team', false, NULL, now() - interval '95 days', now() - interval '14 days', '416728bb-dccc-4ed7-8b75-b8866b21d3cc'),
('d2000000-0000-4000-8000-000000000121', NULL, 'd1000000-0000-4000-8000-000000000005', 'Travel Adapter with Foldable Plug', 3, 3, NULL, 'Drafting', NULL, NULL, 19000, CURRENT_DATE + 30, NULL, NULL, '["Paolo Reyes"]'::jsonb, '["paolo.reyes@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Industrial design drawings being finalized.', 'System Admin', false, NULL, now() - interval '28 days', now() - interval '4 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f'),
('d2000000-0000-4000-8000-000000000122', '1-2026-000122', 'd1000000-0000-4000-8000-000000000006', 'Bifacial Solar Panel Mounting Assembly for Typhoon-Prone Regions', 1, 5, 6, 'Examination', CURRENT_DATE - 130, NULL, 74000, CURRENT_DATE + 10, CURRENT_DATE - 18, NULL, '["Sofia Hernandez", "Engr. Luis Manalo"]'::jsonb, '["sofia.hernandez@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Substantive examination response due soon.', 'Patent Team', false, NULL, now() - interval '150 days', now() - interval '18 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102'),
('d2000000-0000-4000-8000-000000000123', NULL, 'd1000000-0000-4000-8000-000000000006', 'Portable Solar Lantern with Emergency Charging Hub', 2, 1, NULL, 'Client Intake', NULL, NULL, 25000, NULL, NULL, NULL, '["Sofia Hernandez"]'::jsonb, '["sofia.hernandez@demo.dmvipconsulting.com"]'::jsonb, NULL, 'New intake; client preparing prototype documentation.', 'Patent Team', false, NULL, now() - interval '4 days', now() - interval '1 day', '5efc6e98-09ae-4ad9-9030-8b8920c3424f'),
('d2000000-0000-4000-8000-000000000124', '3-2026-000324', 'd1000000-0000-4000-8000-000000000006', 'Solar Street Light Housing', 3, 5, NULL, 'Grant', CURRENT_DATE - 230, NULL, 23000, NULL, NULL, CURRENT_DATE - 140, '["Sofia Hernandez", "Industrial Design Team"]'::jsonb, '["sofia.hernandez@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Registration certificate issued; renewal reminders scheduled.', 'System Admin', false, NULL, now() - interval '250 days', now() - interval '140 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f'),
('d2000000-0000-4000-8000-000000000125', NULL, 'd1000000-0000-4000-8000-000000000006', 'Aurora Solar Monitoring Dashboard Software', 5, 3, NULL, 'Drafting', NULL, NULL, 14000, CURRENT_DATE + 45, NULL, NULL, '["Sofia Hernandez", "Paolo Reyes"]'::jsonb, '["sofia.hernandez@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Source code deposit and ownership documents being compiled.', 'System Admin', false, NULL, now() - interval '25 days', now() - interval '5 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f'),
('d2000000-0000-4000-8000-000000000126', '4-2026-000426', 'd1000000-0000-4000-8000-000000000007', 'MANILA BAY BREWING CO.', 4, 5, NULL, 'Publication', CURRENT_DATE - 80, NULL, 21000, CURRENT_DATE + 48, NULL, CURRENT_DATE - 7, '["Miguel Antonio Tan"]'::jsonb, '["miguel.tan@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Published for opposition; watching brief opened.', 'TM Team', false, NULL, now() - interval '90 days', now() - interval '7 days', '416728bb-dccc-4ed7-8b75-b8866b21d3cc'),
('d2000000-0000-4000-8000-000000000127', NULL, 'd1000000-0000-4000-8000-000000000007', 'SUNSET SESSION IPA', 4, 1, NULL, 'Client Intake', NULL, NULL, 17000, NULL, NULL, NULL, '["Miguel Antonio Tan"]'::jsonb, '["miguel.tan@demo.dmvipconsulting.com"]'::jsonb, NULL, 'New trademark intake; label artwork pending.', 'TM Team', false, NULL, now() - interval '2 days', now() - interval '1 day', '416728bb-dccc-4ed7-8b75-b8866b21d3cc'),
('d2000000-0000-4000-8000-000000000130', '1-2026-000130', 'd1000000-0000-4000-8000-000000000008', 'Herbal Mosquito Repellent Formulation from Lemongrass and Eucalyptus', 1, 5, 6, 'Examination', CURRENT_DATE - 105, NULL, 42000, CURRENT_DATE - 5, CURRENT_DATE - 22, NULL, '["Maria Clara Santos"]'::jsonb, '["maria.santos@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Response to substantive examination report overdue; client follow-up sent.', 'Patent Team', false, NULL, now() - interval '115 days', now() - interval '22 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102'),
('d2000000-0000-4000-8000-000000000131', '4-2026-000431', 'd1000000-0000-4000-8000-000000000009', 'TANAKA PRECISION', 4, 7, NULL, 'Filing', CURRENT_DATE - 6, NULL, 19000, CURRENT_DATE + 50, NULL, NULL, '["Kenji Tanaka"]'::jsonb, '["kenji.tanaka@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Application filed; awaiting filing receipt.', 'TM Team', false, NULL, now() - interval '20 days', now() - interval '6 days', '416728bb-dccc-4ed7-8b75-b8866b21d3cc'),
('d2000000-0000-4000-8000-000000000132', '2-2026-000232', 'd1000000-0000-4000-8000-000000000010', 'Adjustable Prayer Mat with Integrated Compass', 2, 5, 3, 'Examination', CURRENT_DATE - 90, NULL, 24000, CURRENT_DATE + 28, CURRENT_DATE - 9, NULL, '["Aisha Rahman"]'::jsonb, '["aisha.rahman@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Formality examination report under review.', 'Patent Team', false, NULL, now() - interval '100 days', now() - interval '9 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102'),
('d2000000-0000-4000-8000-000000000133', NULL, 'd1000000-0000-4000-8000-000000000011', 'Modular Bamboo Desk Organizer', 3, 3, NULL, 'Drafting', NULL, NULL, 18000, CURRENT_DATE + 30, NULL, NULL, '["Elena Viktoria Muller"]'::jsonb, '["elena.muller@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Design drawings under client revision.', 'System Admin', false, NULL, now() - interval '16 days', now() - interval '3 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f'),
('d2000000-0000-4000-8000-000000000134', '4-2025-000377', 'd1000000-0000-4000-8000-000000000012', 'PACIFIC TRADERS', 4, 5, NULL, 'Completed', CURRENT_DATE - 360, NULL, 16000, NULL, NULL, CURRENT_DATE - 250, '["Harold Chen"]'::jsonb, '["harold.chen@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Registration completed before client account closure.', 'TM Team', true, now() - interval '12 days', now() - interval '380 days', now() - interval '250 days', '416728bb-dccc-4ed7-8b75-b8866b21d3cc'),
('d2000000-0000-4000-8000-000000000135', '1-2025-000188', 'd1000000-0000-4000-8000-000000000002', 'Coconut Water Preservation Process', 1, 5, NULL, 'Grant', CURRENT_DATE - 280, NULL, 46000, NULL, NULL, CURRENT_DATE - 180, '["Lourdes Bautista", "Dr. Ernesto Villanueva"]'::jsonb, '["lourdes.bautista@demo.dmvipconsulting.com"]'::jsonb, NULL, 'Patent granted and archived after client restructuring.', 'Patent Team', true, now() - interval '20 days', now() - interval '300 days', now() - interval '180 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102');

-- Archive the existing placeholder record without deleting it.
UPDATE private.ip_applications
SET is_archived = true, archived_at = now() - interval '2 days'
WHERE application_id = '55432cd2-b73d-49b2-8338-d87fef0db1ff' AND is_archived = false;

UPDATE private.client_profiles
SET is_archived = true, archived_at = now() - interval '2 days'
WHERE client_id = '900a96c1-9586-4303-b16a-b42e42d39a33' AND is_archived = false;

INSERT INTO private.application_tasks (
  task_id, application_id, title, description, is_completed, completed_by, completed_at,
  created_by, created_at, assigned_to, due_date, created_by_name
) VALUES
('d3000000-0000-4000-8000-000000000201', 'd2000000-0000-4000-8000-000000000101', 'Review substantive examination report', 'Assess cited prior art references and identify claim amendments.', false, NULL, NULL, 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '18 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', CURRENT_DATE - 2, 'M. J. Torreja'),
('d3000000-0000-4000-8000-000000000202', 'd2000000-0000-4000-8000-000000000101', 'Draft response to office action', 'Prepare amended claims and arguments for partner review.', false, NULL, NULL, 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '10 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', date_trunc('week', CURRENT_DATE)::date + 2, 'M. J. Torreja'),
('d3000000-0000-4000-8000-000000000203', 'd2000000-0000-4000-8000-000000000101', 'Schedule client consultation on claim amendments', 'Align claim scope with commercial product roadmap.', true, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '6 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '15 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', CURRENT_DATE - 8, 'G. V. Ong'),
('d3000000-0000-4000-8000-000000000204', 'd2000000-0000-4000-8000-000000000102', 'Finalize utility model claims', 'Incorporate client feedback on the calibration jig claims.', false, NULL, NULL, 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '8 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', CURRENT_DATE + 7, 'M. J. Torreja'),
('d3000000-0000-4000-8000-000000000205', 'd2000000-0000-4000-8000-000000000102', 'File request for formality examination', 'Submit the request and pay the formality examination fee.', true, 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '5 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '9 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', CURRENT_DATE - 6, 'M. J. Torreja'),
('d3000000-0000-4000-8000-000000000206', 'd2000000-0000-4000-8000-000000000103', 'Confirm e-Gazette publication details', 'Verify bibliographic data against the filed application.', true, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '8 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '14 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', CURRENT_DATE - 9, 'G. V. Ong'),
('d3000000-0000-4000-8000-000000000207', 'd2000000-0000-4000-8000-000000000105', 'Secure registration certificate from IPOPHL', 'Claim the issued certificate and file the physical copy.', true, 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '118 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '135 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', CURRENT_DATE - 120, 'M. J. Torreja'),
('d3000000-0000-4000-8000-000000000208', 'd2000000-0000-4000-8000-000000000105', 'Send annuity schedule reminder to client', 'Prepare the maintenance fee calendar for the granted patent.', false, NULL, NULL, 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '110 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', CURRENT_DATE + 14, 'M. J. Torreja'),
('d3000000-0000-4000-8000-000000000209', 'd2000000-0000-4000-8000-000000000106', 'Prepare subsequent examination response', 'Address the examiner observations on the moisture probe.', false, NULL, NULL, 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '15 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', CURRENT_DATE + 14, 'M. J. Torreja'),
('d3000000-0000-4000-8000-000000000210', 'd2000000-0000-4000-8000-000000000106', 'Compile supporting test data', 'Gather field test results for the amended claims.', false, NULL, NULL, 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '12 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', CURRENT_DATE + 7, 'M. J. Torreja'),
('d3000000-0000-4000-8000-000000000211', 'd2000000-0000-4000-8000-000000000110', 'Review cold chain office action', 'Assess the substantive examination report and cited references.', false, NULL, NULL, 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '20 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', CURRENT_DATE + 5, 'M. J. Torreja'),
('d3000000-0000-4000-8000-000000000212', 'd2000000-0000-4000-8000-000000000110', 'Draft response with amended claims', 'Narrow the monitoring claim to the sensor fusion feature.', false, NULL, NULL, 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '15 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', date_trunc('week', CURRENT_DATE)::date + 3, 'M. J. Torreja'),
('d3000000-0000-4000-8000-000000000213', 'd2000000-0000-4000-8000-000000000112', 'Collect orthographic drawings from client', 'Obtain complete six-view drawings for the sorting chute.', false, NULL, NULL, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '6 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', date_trunc('week', CURRENT_DATE)::date + 5, 'G. V. Ong'),
('d3000000-0000-4000-8000-000000000214', 'd2000000-0000-4000-8000-000000000114', 'Prepare registrability response', 'Draft the response to the registrability report.', false, NULL, NULL, '416728bb-dccc-4ed7-8b75-b8866b21d3cc', now() - interval '25 days', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', CURRENT_DATE - 4, 'E. N. Dellava'),
('d3000000-0000-4000-8000-000000000215', 'd2000000-0000-4000-8000-000000000114', 'Secure client signature on authorization', 'Obtain the signed authorization for the examiner response.', false, NULL, NULL, '416728bb-dccc-4ed7-8b75-b8866b21d3cc', now() - interval '20 days', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', CURRENT_DATE + 10, 'E. N. Dellava'),
('d3000000-0000-4000-8000-000000000216', 'd2000000-0000-4000-8000-000000000116', 'Review complete specification draft', 'Check the process claims against the plant trial results.', false, NULL, NULL, 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '18 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', date_trunc('week', CURRENT_DATE)::date + 4, 'M. J. Torreja'),
('d3000000-0000-4000-8000-000000000217', 'd2000000-0000-4000-8000-000000000120', 'Clarify specimen requirements', 'Respond to the formality examiner on specimen use.', false, NULL, NULL, '416728bb-dccc-4ed7-8b75-b8866b21d3cc', now() - interval '12 days', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', CURRENT_DATE + 12, 'E. N. Dellava'),
('d3000000-0000-4000-8000-000000000218', 'd2000000-0000-4000-8000-000000000122', 'Respond to substantive examination report', 'Prepare the response and claim amendments.', false, NULL, NULL, 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '15 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', CURRENT_DATE + 6, 'M. J. Torreja'),
('d3000000-0000-4000-8000-000000000219', 'd2000000-0000-4000-8000-000000000122', 'Coordinate response fee payment with finance', 'Secure approval for the response fee disbursement.', false, NULL, NULL, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '12 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', CURRENT_DATE - 1, 'G. V. Ong'),
('d3000000-0000-4000-8000-000000000220', 'd2000000-0000-4000-8000-000000000123', 'Conduct initial IP assessment', 'Evaluate patentability of the portable solar lantern.', false, NULL, NULL, 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '3 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', CURRENT_DATE + 10, 'M. J. Torreja'),
('d3000000-0000-4000-8000-000000000221', 'd2000000-0000-4000-8000-000000000126', 'Monitor publication opposition window', 'Track the opposition period for the brewing mark.', true, '416728bb-dccc-4ed7-8b75-b8866b21d3cc', now() - interval '4 days', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', now() - interval '30 days', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', CURRENT_DATE - 2, 'E. N. Dellava'),
('d3000000-0000-4000-8000-000000000222', 'd2000000-0000-4000-8000-000000000130', 'Draft response to examination report', 'Prepare arguments distinguishing the herbal formulation.', false, NULL, NULL, 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '20 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', CURRENT_DATE - 5, 'M. J. Torreja'),
('d3000000-0000-4000-8000-000000000223', 'd2000000-0000-4000-8000-000000000130', 'Secure inventor declaration', 'Obtain the notarized declaration from the sole inventor.', true, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '15 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '25 days', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', CURRENT_DATE - 18, 'G. V. Ong'),
('d3000000-0000-4000-8000-000000000224', 'd2000000-0000-4000-8000-000000000132', 'Review formality examination report', 'Assess the examiner comments on the prayer mat drawings.', false, NULL, NULL, 'f0df3f63-097d-4a8e-b72c-d45784a87102', now() - interval '8 days', 'f0df3f63-097d-4a8e-b72c-d45784a87102', CURRENT_DATE + 15, 'M. J. Torreja'),
('d3000000-0000-4000-8000-000000000225', 'd2000000-0000-4000-8000-000000000131', 'Verify trademark specimens', 'Check that the submitted specimen matches the drawing.', false, NULL, NULL, '416728bb-dccc-4ed7-8b75-b8866b21d3cc', now() - interval '5 days', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', CURRENT_DATE + 9, 'E. N. Dellava');

INSERT INTO private.invoices (
  invoice_id, invoice_number, client_id, application_id, issue_date, due_date, status, notes,
  vatable_sales, vat_amount, vat_exempt_sales, zero_rated_sales, total_amount, amount_paid,
  ewt_amount, created_by, created_at, updated_at, official_invoice_number, created_by_name
) VALUES
('d4000000-0000-4000-8000-000000000301', NULL, 'd1000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-000000000101', CURRENT_DATE - 100, CURRENT_DATE - 70, 'Paid', 'Billing for examination response and prosecution fees.', 75000, 9000, 0, 0, 84000, 0, 0, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '100 days', now() - interval '100 days', 'SI-2026-0001', 'G. V. Ong'),
('d4000000-0000-4000-8000-000000000302', NULL, 'd1000000-0000-4000-8000-000000000002', 'd2000000-0000-4000-8000-000000000105', CURRENT_DATE - 180, CURRENT_DATE - 150, 'Paid', 'Grant-stage professional fees and prior art search.', 120000, 14400, 0, 0, 134400, 0, 0, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '180 days', now() - interval '180 days', 'SI-2026-0002', 'G. V. Ong'),
('d4000000-0000-4000-8000-000000000303', NULL, 'd1000000-0000-4000-8000-000000000003', 'd2000000-0000-4000-8000-000000000110', CURRENT_DATE - 65, CURRENT_DATE - 35, 'Partially Paid', 'Examination response billing; balance due on completion.', 68000, 8160, 0, 0, 76160, 0, 0, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '65 days', now() - interval '65 days', 'SI-2026-0003', 'G. V. Ong'),
('d4000000-0000-4000-8000-000000000304', NULL, 'd1000000-0000-4000-8000-000000000004', 'd2000000-0000-4000-8000-000000000114', CURRENT_DATE - 60, CURRENT_DATE - 30, 'Overdue', 'Registrability response billing; follow-up sent to client.', 30000, 3600, 0, 0, 33600, 0, 0, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '60 days', now() - interval '60 days', 'SI-2026-0004', 'G. V. Ong'),
('d4000000-0000-4000-8000-000000000305', NULL, 'd1000000-0000-4000-8000-000000000005', 'd2000000-0000-4000-8000-000000000118', CURRENT_DATE - 155, CURRENT_DATE - 125, 'Paid', 'Copyright registration package for the booking platform.', 100000, 12000, 0, 0, 112000, 0, 0, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '155 days', now() - interval '155 days', 'SI-2026-0005', 'G. V. Ong'),
('d4000000-0000-4000-8000-000000000306', NULL, 'd1000000-0000-4000-8000-000000000006', 'd2000000-0000-4000-8000-000000000122', CURRENT_DATE - 40, CURRENT_DATE - 10, 'Overdue', 'Substantive examination response billing; reminder scheduled.', 80000, 9600, 0, 0, 89600, 0, 0, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '40 days', now() - interval '40 days', 'SI-2026-0006', 'G. V. Ong'),
('d4000000-0000-4000-8000-000000000307', NULL, 'd1000000-0000-4000-8000-000000000007', 'd2000000-0000-4000-8000-000000000126', CURRENT_DATE - 30, CURRENT_DATE + 10, 'Issued', 'Publication-stage billing for the house mark.', 38000, 4560, 0, 0, 42560, 0, 0, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '30 days', now() - interval '30 days', 'SI-2026-0007', 'G. V. Ong'),
('d4000000-0000-4000-8000-000000000308', NULL, 'd1000000-0000-4000-8000-000000000005', 'd2000000-0000-4000-8000-000000000120', CURRENT_DATE - 25, CURRENT_DATE + 5, 'Issued', 'Trademark formality response billing.', 32000, 3840, 0, 0, 35840, 0, 0, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '25 days', now() - interval '25 days', 'SI-2026-0008', 'G. V. Ong'),
('d4000000-0000-4000-8000-000000000309', NULL, 'd1000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-000000000102', CURRENT_DATE - 5, CURRENT_DATE + 25, 'Issued', 'Utility model filing package.', 35000, 4200, 0, 0, 39200, 0, 0, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '5 days', now() - interval '5 days', 'SI-2026-0009', 'G. V. Ong'),
('d4000000-0000-4000-8000-000000000310', NULL, 'd1000000-0000-4000-8000-000000000004', 'd2000000-0000-4000-8000-000000000116', CURRENT_DATE - 35, CURRENT_DATE - 5, 'Partially Paid', 'Patent filing and documentation package; balance outstanding.', 60000, 7200, 0, 0, 67200, 0, 0, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '35 days', now() - interval '35 days', 'SI-2026-0010', 'G. V. Ong'),
('d4000000-0000-4000-8000-000000000311', NULL, 'd1000000-0000-4000-8000-000000000005', 'd2000000-0000-4000-8000-000000000119', CURRENT_DATE - 10, CURRENT_DATE + 20, 'Draft', 'Draft billing pending confirmation of deposit requirements.', 23000, 2760, 0, 0, 25760, 0, 0, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '10 days', now() - interval '10 days', NULL, 'G. V. Ong'),
('d4000000-0000-4000-8000-000000000312', NULL, 'd1000000-0000-4000-8000-000000000006', 'd2000000-0000-4000-8000-000000000124', CURRENT_DATE - 120, CURRENT_DATE - 90, 'Cancelled', 'Cancelled duplicate billing for the design registration.', 25000, 3000, 0, 0, 28000, 0, 0, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '120 days', now() - interval '120 days', NULL, 'G. V. Ong');

INSERT INTO private.invoice_line_items (
  line_item_id, invoice_id, description, quantity, unit_cost, total_amount, line_type, is_vatable, sort_order, created_at
) VALUES
('d5000000-0000-4000-8000-000000000401', 'd4000000-0000-4000-8000-000000000301', 'Professional fees for examination response', 1, 60000, 60000, 'professional_fee', true, 1, now() - interval '100 days'),
('d5000000-0000-4000-8000-000000000402', 'd4000000-0000-4000-8000-000000000301', 'Filing and prosecution fees', 1, 15000, 15000, 'filing_fee', true, 2, now() - interval '100 days'),
('d5000000-0000-4000-8000-000000000403', 'd4000000-0000-4000-8000-000000000302', 'Professional fees for grant-stage prosecution', 1, 95000, 95000, 'professional_fee', true, 1, now() - interval '180 days'),
('d5000000-0000-4000-8000-000000000404', 'd4000000-0000-4000-8000-000000000302', 'Prior art search and opinion', 1, 25000, 25000, 'search_fee', true, 2, now() - interval '180 days'),
('d5000000-0000-4000-8000-000000000405', 'd4000000-0000-4000-8000-000000000303', 'Professional fees for office action response', 1, 55000, 55000, 'professional_fee', true, 1, now() - interval '65 days'),
('d5000000-0000-4000-8000-000000000406', 'd4000000-0000-4000-8000-000000000303', 'Filing fees', 1, 13000, 13000, 'filing_fee', true, 2, now() - interval '65 days'),
('d5000000-0000-4000-8000-000000000407', 'd4000000-0000-4000-8000-000000000304', 'Professional fees for registrability response', 1, 25000, 25000, 'professional_fee', true, 1, now() - interval '60 days'),
('d5000000-0000-4000-8000-000000000408', 'd4000000-0000-4000-8000-000000000304', 'Filing fees', 1, 5000, 5000, 'filing_fee', true, 2, now() - interval '60 days'),
('d5000000-0000-4000-8000-000000000409', 'd4000000-0000-4000-8000-000000000305', 'Professional fees for copyright registration', 1, 85000, 85000, 'professional_fee', true, 1, now() - interval '155 days'),
('d5000000-0000-4000-8000-000000000410', 'd4000000-0000-4000-8000-000000000305', 'Registration and deposit fees', 1, 15000, 15000, 'registration_fee', true, 2, now() - interval '155 days'),
('d5000000-0000-4000-8000-000000000411', 'd4000000-0000-4000-8000-000000000306', 'Professional fees for substantive response', 1, 70000, 70000, 'professional_fee', true, 1, now() - interval '40 days'),
('d5000000-0000-4000-8000-000000000412', 'd4000000-0000-4000-8000-000000000306', 'Filing fees', 1, 10000, 10000, 'filing_fee', true, 2, now() - interval '40 days'),
('d5000000-0000-4000-8000-000000000413', 'd4000000-0000-4000-8000-000000000307', 'Professional fees for publication stage', 1, 33000, 33000, 'professional_fee', true, 1, now() - interval '30 days'),
('d5000000-0000-4000-8000-000000000414', 'd4000000-0000-4000-8000-000000000307', 'Publication fees', 1, 5000, 5000, 'filing_fee', true, 2, now() - interval '30 days'),
('d5000000-0000-4000-8000-000000000415', 'd4000000-0000-4000-8000-000000000308', 'Professional fees for formality response', 1, 27000, 27000, 'professional_fee', true, 1, now() - interval '25 days'),
('d5000000-0000-4000-8000-000000000416', 'd4000000-0000-4000-8000-000000000308', 'Filing fees', 1, 5000, 5000, 'filing_fee', true, 2, now() - interval '25 days'),
('d5000000-0000-4000-8000-000000000417', 'd4000000-0000-4000-8000-000000000309', 'Professional fees for utility model filing', 1, 30000, 30000, 'professional_fee', true, 1, now() - interval '5 days'),
('d5000000-0000-4000-8000-000000000418', 'd4000000-0000-4000-8000-000000000309', 'Filing fees', 1, 5000, 5000, 'filing_fee', true, 2, now() - interval '5 days'),
('d5000000-0000-4000-8000-000000000419', 'd4000000-0000-4000-8000-000000000310', 'Professional fees for patent filing', 1, 50000, 50000, 'professional_fee', true, 1, now() - interval '35 days'),
('d5000000-0000-4000-8000-000000000420', 'd4000000-0000-4000-8000-000000000310', 'Documentation and filing fees', 1, 10000, 10000, 'filing_fee', true, 2, now() - interval '35 days'),
('d5000000-0000-4000-8000-000000000421', 'd4000000-0000-4000-8000-000000000311', 'Professional fees for copyright filing', 1, 20000, 20000, 'professional_fee', true, 1, now() - interval '10 days'),
('d5000000-0000-4000-8000-000000000422', 'd4000000-0000-4000-8000-000000000311', 'Deposit fees', 1, 3000, 3000, 'filing_fee', true, 2, now() - interval '10 days'),
('d5000000-0000-4000-8000-000000000423', 'd4000000-0000-4000-8000-000000000312', 'Professional fees for design registration', 1, 22000, 22000, 'professional_fee', true, 1, now() - interval '120 days'),
('d5000000-0000-4000-8000-000000000424', 'd4000000-0000-4000-8000-000000000312', 'Registration fees', 1, 3000, 3000, 'registration_fee', true, 2, now() - interval '120 days');

INSERT INTO private.invoice_payments (
  payment_id, invoice_id, receipt_number, amount, payment_date, payment_method, ewt_amount,
  ewt_rate, notes, proof_image_path, recorded_by, created_at, official_receipt_number, recorded_by_name
) VALUES
('d6000000-0000-4000-8000-000000000501', 'd4000000-0000-4000-8000-000000000301', NULL, 50000, CURRENT_DATE - 58, 'Bank Transfer', 0, NULL, 'First installment received.', NULL, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '58 days', 'OR-2026-0001', 'G. V. Ong'),
('d6000000-0000-4000-8000-000000000502', 'd4000000-0000-4000-8000-000000000301', NULL, 34000, CURRENT_DATE - 46, 'Bank Transfer', 0, NULL, 'Final installment received.', NULL, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '46 days', 'OR-2026-0002', 'G. V. Ong'),
('d6000000-0000-4000-8000-000000000503', 'd4000000-0000-4000-8000-000000000302', NULL, 120000, CURRENT_DATE - 160, 'Check', 14400, 0.12, 'Paid via manager check with 12 percent EWT.', NULL, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '160 days', 'OR-2026-0003', 'G. V. Ong'),
('d6000000-0000-4000-8000-000000000504', 'd4000000-0000-4000-8000-000000000305', NULL, 60000, CURRENT_DATE - 150, 'Bank Transfer', 0, NULL, 'Advance payment for copyright registration.', NULL, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '150 days', 'OR-2026-0004', 'G. V. Ong'),
('d6000000-0000-4000-8000-000000000505', 'd4000000-0000-4000-8000-000000000305', NULL, 52000, CURRENT_DATE - 140, 'Bank Transfer', 0, NULL, 'Balance settled.', NULL, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '140 days', 'OR-2026-0005', 'G. V. Ong'),
('d6000000-0000-4000-8000-000000000506', 'd4000000-0000-4000-8000-000000000303', NULL, 40000, CURRENT_DATE - 50, 'GCash', 0, NULL, 'Partial payment received.', NULL, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '50 days', 'OR-2026-0006', 'G. V. Ong'),
('d6000000-0000-4000-8000-000000000507', 'd4000000-0000-4000-8000-000000000303', NULL, 20000, CURRENT_DATE - 20, 'GCash', 0, NULL, 'Second partial payment.', NULL, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '20 days', 'OR-2026-0007', 'G. V. Ong'),
('d6000000-0000-4000-8000-000000000508', 'd4000000-0000-4000-8000-000000000310', NULL, 30000, CURRENT_DATE - 8, 'Bank Transfer', 0, NULL, 'First installment for patent filing.', NULL, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '8 days', 'OR-2026-0008', 'G. V. Ong'),
('d6000000-0000-4000-8000-000000000509', 'd4000000-0000-4000-8000-000000000310', NULL, 20000, CURRENT_DATE - 2, 'Bank Transfer', 0, NULL, 'Second installment received.', NULL, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '2 days', 'OR-2026-0009', 'G. V. Ong'),
('d6000000-0000-4000-8000-000000000510', 'd4000000-0000-4000-8000-000000000310', NULL, 10000, CURRENT_DATE - 1, 'Cash', 0, NULL, 'Over-the-counter payment.', NULL, '5efc6e98-09ae-4ad9-9030-8b8920c3424f', now() - interval '1 day', 'OR-2026-0010', 'G. V. Ong');

INSERT INTO private.notifications (
  id, user_id, actor_id, title, message, link, is_read, created_at
) VALUES
('d7000000-0000-4000-8000-000000000601', '57c75769-f2e8-4163-a906-b58afd764904', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'Task assigned to you', 'G. V. Ong assigned you the task "Respond to substantive examination report" for "Bifacial Solar Panel Mounting Assembly for Typhoon-Prone Regions" (due in 6 days).', '/application/timeline', false, now() - interval '1 day'),
('d7000000-0000-4000-8000-000000000602', '57c75769-f2e8-4163-a906-b58afd764904', 'f0df3f63-097d-4a8e-b72c-d45784a87102', 'Task completed', 'M. J. Torreja completed the task "Secure registration certificate from IPOPHL" for "AI-Assisted Rice Leaf Disease Detection Using Multispectral Imaging".', '/application/timeline', true, now() - interval '118 days'),
('d7000000-0000-4000-8000-000000000603', '57c75769-f2e8-4163-a906-b58afd764904', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', 'New Task Added', 'E. N. Dellava added the task "Verify trademark specimens" to "TANAKA PRECISION" (due in 9 days).', '/application/timeline', false, now() - interval '3 days'),
('d7000000-0000-4000-8000-000000000604', '57c75769-f2e8-4163-a906-b58afd764904', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'Backup completed', 'Scheduled database backup completed successfully. Database and storage snapshots are available.', '/system/backups', true, now() - interval '2 days'),
('d7000000-0000-4000-8000-000000000605', '57c75769-f2e8-4163-a906-b58afd764904', 'f0df3f63-097d-4a8e-b72c-d45784a87102', 'Deadline approaching', 'Response to the substantive examination report for "Real-Time Cold Chain Monitoring System for Reefer Containers" is due this week.', '/application/timeline', false, now() - interval '1 day'),
('d7000000-0000-4000-8000-000000000606', '57c75769-f2e8-4163-a906-b58afd764904', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', 'New invoice recorded', 'Invoice SI-2026-0007 was issued to Manila Bay Brewing Co. for the publication-stage billing.', '/invoices', false, now() - interval '5 days'),
('d7000000-0000-4000-8000-000000000607', '57c75769-f2e8-4163-a906-b58afd764904', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'Archive retention warning', 'An archived item is approaching the end of its 30-day retention window. Review or extend before it is purged.', '/archive', false, now() - interval '1 day'),
('d7000000-0000-4000-8000-000000000608', '57c75769-f2e8-4163-a906-b58afd764904', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'File uploaded', 'A specification file was uploaded to "Autonomous Warehouse Inventory Drone with Vision-Based Shelf Mapping".', '/files', true, now() - interval '12 days'),
('d7000000-0000-4000-8000-000000000609', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'f0df3f63-097d-4a8e-b72c-d45784a87102', 'Task assigned to you', 'M. J. Torreja assigned you the task "Coordinate response fee payment with finance" for "Bifacial Solar Panel Mounting Assembly for Typhoon-Prone Regions".', '/application/timeline', false, now() - interval '2 days'),
('d7000000-0000-4000-8000-000000000610', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', 'Payment recorded', 'A payment of PHP 30,000 was recorded for invoice SI-2026-0010.', '/invoices', true, now() - interval '8 days'),
('d7000000-0000-4000-8000-000000000611', 'f0df3f63-097d-4a8e-b72c-d45784a87102', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'New Task Added', 'G. V. Ong added the task "Collect orthographic drawings from client" to "Modular Parcel Sorting Chute".', '/application/timeline', false, now() - interval '6 days'),
('d7000000-0000-4000-8000-000000000612', 'f0df3f63-097d-4a8e-b72c-d45784a87102', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'Client intake submitted', 'A new client intake was submitted for Aurora Solar Solutions (Portable Solar Lantern with Emergency Charging Hub).', '/application/timeline', false, now() - interval '4 days'),
('d7000000-0000-4000-8000-000000000613', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'Trademark filing received', 'The filing receipt for TANAKA PRECISION was received and attached to the case.', '/files', false, now() - interval '6 days'),
('d7000000-0000-4000-8000-000000000614', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', 'f0df3f63-097d-4a8e-b72c-d45784a87102', 'Task completed', 'M. J. Torreja completed the task "Secure registration certificate from IPOPHL".', '/application/timeline', true, now() - interval '118 days');

INSERT INTO private.audit_logs (log_id, actor_id, details, severity_level, ip_address, event_type, changes, "timestamp")
SELECT
  ('d8000000-0000-4000-8000-' || lpad((1000 + g)::text, 12, '0'))::uuid,
  (CASE (g % 3)
    WHEN 0 THEN '5efc6e98-09ae-4ad9-9030-8b8920c3424f'
    WHEN 1 THEN 'f0df3f63-097d-4a8e-b72c-d45784a87102'
    ELSE '416728bb-dccc-4ed7-8b75-b8866b21d3cc'
  END)::uuid,
  CASE (g % 3)
    WHEN 0 THEN 'G. V. Ong signed in successfully'
    WHEN 1 THEN 'M. J. Torreja signed in successfully'
    ELSE 'E. N. Dellava signed in successfully'
  END,
  'notice',
  (CASE (g % 3)
    WHEN 0 THEN '203.177.45.10'
    WHEN 1 THEN '112.198.45.22'
    ELSE '49.145.106.8'
  END)::inet,
  'Logged In', NULL,
  now() - (g * interval '4 days') - interval '3 hours'
FROM generate_series(1, 20) AS g;

WITH base AS (
  SELECT a.application_id, a.title_of_invention, a.team_assigned, a.created_at,
         coalesce(
           nullif(btrim(c.company_name), ''),
           nullif(btrim(concat_ws(' ', c.first_name, c.last_name)), ''),
           'Unknown Client'
         ) AS client_name,
         row_number() OVER (ORDER BY a.created_at) AS rn
  FROM private.ip_applications a
  JOIN private.client_profiles c ON c.client_id = a.client_id
  WHERE a.application_id::text LIKE 'd2000000-%'
)
INSERT INTO private.audit_logs (log_id, actor_id, details, severity_level, ip_address, event_type, changes, "timestamp")
SELECT
  ('d8000000-0000-4000-8000-' || lpad((1100 + rn)::text, 12, '0'))::uuid,
  (CASE team_assigned
    WHEN 'Patent Team' THEN 'f0df3f63-097d-4a8e-b72c-d45784a87102'
    WHEN 'TM Team' THEN '416728bb-dccc-4ed7-8b75-b8866b21d3cc'
    ELSE '5efc6e98-09ae-4ad9-9030-8b8920c3424f'
  END)::uuid,
  (CASE team_assigned
    WHEN 'Patent Team' THEN 'M. J. Torreja'
    WHEN 'TM Team' THEN 'E. N. Dellava'
    ELSE 'G. V. Ong'
  END) || ' submitted application "' || title_of_invention || '" for ' || client_name || '.',
  'notice',
  ('203.177.45.' || (10 + (rn % 20))::text)::inet,
  'Submitted Application', NULL,
  created_at + interval '7 minutes'
FROM base;

INSERT INTO private.audit_logs (log_id, actor_id, details, severity_level, ip_address, event_type, changes, "timestamp")
SELECT
  ('d8000000-0000-4000-8000-' || lpad((1200 + row_number() OVER (ORDER BY i.created_at))::text, 12, '0'))::uuid,
  i.created_by,
  coalesce(i.created_by_name, 'Staff') || ' created invoice ' || coalesce(i.official_invoice_number, i.invoice_number) || ' for "' || a.title_of_invention || '".',
  'notice',
  '203.177.45.30'::inet,
  'Created Invoice', NULL,
  i.created_at + interval '6 minutes'
FROM private.invoices i
JOIN private.ip_applications a ON a.application_id = i.application_id
WHERE i.invoice_id::text LIKE 'd4000000-%';

INSERT INTO private.audit_logs (log_id, actor_id, details, severity_level, ip_address, event_type, changes, "timestamp")
SELECT
  ('d8000000-0000-4000-8000-' || lpad((1300 + row_number() OVER (ORDER BY p.created_at))::text, 12, '0'))::uuid,
  p.recorded_by,
  coalesce(p.recorded_by_name, 'Staff') || ' recorded a payment of PHP ' || trim(to_char(p.amount, 'FM999,999,990.00')) || ' for invoice ' || coalesce(i.official_invoice_number, i.invoice_number) || '.',
  'notice',
  '203.177.45.31'::inet,
  'Recorded Payment', NULL,
  p.created_at
FROM private.invoice_payments p
JOIN private.invoices i ON i.invoice_id = p.invoice_id
WHERE p.payment_id::text LIKE 'd6000000-%';

INSERT INTO private.audit_logs (log_id, actor_id, details, severity_level, ip_address, event_type, changes, "timestamp")
SELECT
  ('d8000000-0000-4000-8000-' || lpad((1400 + row_number() OVER (ORDER BY t.created_at))::text, 12, '0'))::uuid,
  t.created_by,
  coalesce(t.created_by_name, 'Staff') || ' added task "' || t.title || '" to "' || a.title_of_invention || '".',
  'notice',
  '203.177.45.40'::inet,
  'Added Task', NULL,
  t.created_at + interval '5 minutes'
FROM private.application_tasks t
JOIN private.ip_applications a ON a.application_id = t.application_id
WHERE t.task_id::text LIKE 'd3000000-%';

INSERT INTO private.audit_logs (log_id, actor_id, details, severity_level, ip_address, event_type, changes, "timestamp")
SELECT
  ('d8000000-0000-4000-8000-' || lpad((1450 + row_number() OVER (ORDER BY t.completed_at))::text, 12, '0'))::uuid,
  t.completed_by,
  coalesce((SELECT nullif(btrim(concat_ws(' ', u.first_name, u.last_name)), '') FROM private.user_profiles u WHERE u.user_id = t.completed_by), 'Staff') || ' completed task "' || t.title || '" in "' || a.title_of_invention || '".',
  'notice',
  '203.177.45.41'::inet,
  'Completed Task', NULL,
  t.completed_at
FROM private.application_tasks t
JOIN private.ip_applications a ON a.application_id = t.application_id
WHERE t.task_id::text LIKE 'd3000000-%' AND t.is_completed;

INSERT INTO private.audit_logs (log_id, actor_id, details, severity_level, ip_address, event_type, changes, "timestamp")
SELECT
  ('d8000000-0000-4000-8000-' || lpad((2000 + row_number() OVER (ORDER BY c.client_id))::text, 12, '0'))::uuid,
  (CASE x.team_assigned
    WHEN 'Patent Team' THEN 'f0df3f63-097d-4a8e-b72c-d45784a87102'
    WHEN 'TM Team' THEN '416728bb-dccc-4ed7-8b75-b8866b21d3cc'
    ELSE '5efc6e98-09ae-4ad9-9030-8b8920c3424f'
  END)::uuid,
  (CASE x.team_assigned
    WHEN 'Patent Team' THEN 'M. J. Torreja'
    WHEN 'TM Team' THEN 'E. N. Dellava'
    ELSE 'G. V. Ong'
  END) || ' registered client "' ||
  coalesce(
    nullif(btrim(c.company_name), ''),
    nullif(btrim(concat_ws(' ', c.first_name, c.last_name)), ''),
    'Unknown Client'
  ) || '".',
  'notice',
  ('203.177.45.' || (20 + (row_number() OVER (ORDER BY c.client_id) % 20))::text)::inet,
  'Registered Client', NULL,
  c.created_at + interval '3 minutes'
FROM private.client_profiles c
JOIN LATERAL (
  SELECT a.team_assigned
  FROM private.ip_applications a
  WHERE a.client_id = c.client_id
  ORDER BY a.created_at ASC
  LIMIT 1
) x ON true
WHERE c.client_id::text LIKE 'd1000000-%';

INSERT INTO private.audit_logs (log_id, actor_id, details, severity_level, ip_address, event_type, changes, "timestamp") VALUES
('d8000000-0000-4000-8000-000000001501', 'f0df3f63-097d-4a8e-b72c-d45784a87102', 'M. J. Torreja updated status of "Autonomous Warehouse Inventory Drone with Vision-Based Shelf Mapping" from Filing to Examination.', 'notice', '203.177.45.15'::inet, 'Updated Status', '{"status": {"old": "Filing", "new": "Examination"}}'::jsonb, now() - interval '110 days'),
('d8000000-0000-4000-8000-000000001502', 'f0df3f63-097d-4a8e-b72c-d45784a87102', 'M. J. Torreja updated status of "Real-Time Cold Chain Monitoring System for Reefer Containers" from Filing to Examination.', 'notice', '203.177.45.15'::inet, 'Updated Status', '{"status": {"old": "Filing", "new": "Examination"}}'::jsonb, now() - interval '103 days'),
('d8000000-0000-4000-8000-000000001503', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', 'E. N. Dellava updated status of "CEBU PACIFIC FOODS" from Filing to Examination.', 'notice', '112.198.45.23'::inet, 'Updated Status', '{"status": {"old": "Filing", "new": "Examination"}}'::jsonb, now() - interval '90 days'),
('d8000000-0000-4000-8000-000000001504', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'G. V. Ong updated status of "Bayanihan Warehouse OS Inventory Module v3.2" from Filing to Publication.', 'notice', '49.145.106.9'::inet, 'Updated Status', '{"status": {"old": "Filing", "new": "Publication"}}'::jsonb, now() - interval '65 days'),
('d8000000-0000-4000-8000-000000001505', 'f0df3f63-097d-4a8e-b72c-d45784a87102', 'M. J. Torreja updated status of "Bifacial Solar Panel Mounting Assembly for Typhoon-Prone Regions" from Filing to Examination.', 'notice', '203.177.45.15'::inet, 'Updated Status', '{"status": {"old": "Filing", "new": "Examination"}}'::jsonb, now() - interval '122 days'),
('d8000000-0000-4000-8000-000000001506', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', 'E. N. Dellava updated status of "MANILA BAY BREWING CO." from Filing to Publication.', 'notice', '112.198.45.23'::inet, 'Updated Status', '{"status": {"old": "Filing", "new": "Publication"}}'::jsonb, now() - interval '73 days'),
('d8000000-0000-4000-8000-000000001507', 'f0df3f63-097d-4a8e-b72c-d45784a87102', 'M. J. Torreja updated status of "AI-Assisted Rice Leaf Disease Detection Using Multispectral Imaging" from Examination to Grant.', 'notice', '203.177.45.15'::inet, 'Updated Status', '{"status": {"old": "Examination", "new": "Grant"}}'::jsonb, now() - interval '180 days'),
('d8000000-0000-4000-8000-000000001508', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', 'E. N. Dellava updated status of "MABUHAY AGRI" from Filing to Grant.', 'notice', '112.198.45.23'::inet, 'Updated Status', '{"status": {"old": "Filing", "new": "Grant"}}'::jsonb, now() - interval '150 days');

INSERT INTO private.audit_logs (log_id, actor_id, details, severity_level, ip_address, event_type, changes, "timestamp") VALUES
('d8000000-0000-4000-8000-000000001601', 'f0df3f63-097d-4a8e-b72c-d45784a87102', 'M. J. Torreja edited remarks of "Autonomous Warehouse Inventory Drone with Vision-Based Shelf Mapping".', 'notice', '203.177.45.15'::inet, 'Edited Application', '{"remarks": {"old": "Response in preparation.", "new": "Substantive examination report received; response due this week."}}'::jsonb, now() - interval '25 days'),
('d8000000-0000-4000-8000-000000001602', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'G. V. Ong edited fees of "AI-Assisted Rice Leaf Disease Detection Using Multispectral Imaging".', 'notice', '49.145.106.9'::inet, 'Edited Application', '{"fees": {"old": 70000, "new": 72000}}'::jsonb, now() - interval '130 days'),
('d8000000-0000-4000-8000-000000001603', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', 'E. N. Dellava edited deadline of "LAKBAY".', 'notice', '112.198.45.23'::inet, 'Edited Application', '{"deadline": {"old": null, "new": "next month"}}'::jsonb, now() - interval '20 days'),
('d8000000-0000-4000-8000-000000001604', 'f0df3f63-097d-4a8e-b72c-d45784a87102', 'M. J. Torreja edited mailing date of "Real-Time Cold Chain Monitoring System for Reefer Containers".', 'notice', '203.177.45.15'::inet, 'Edited Application', '{"mailing_date": {"old": null, "new": "recent"}}'::jsonb, now() - interval '30 days'),
('d8000000-0000-4000-8000-000000001605', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'G. V. Ong edited remarks of "Lakbay Travel Booking Platform v2.0".', 'notice', '49.145.106.9'::inet, 'Edited Application', '{"remarks": {"old": "Certificate processing underway.", "new": "Certificate of copyright registration issued."}}'::jsonb, now() - interval '95 days'),
('d8000000-0000-4000-8000-000000001606', 'f0df3f63-097d-4a8e-b72c-d45784a87102', 'M. J. Torreja edited office action of "Adjustable Prayer Mat with Integrated Compass".', 'notice', '203.177.45.15'::inet, 'Edited Application', '{"type_of_office_action_id": {"old": 6, "new": 3}}'::jsonb, now() - interval '15 days');

INSERT INTO private.audit_logs (log_id, actor_id, details, severity_level, ip_address, event_type, changes, "timestamp") VALUES
('d8000000-0000-4000-8000-000000001701', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'G. V. Ong archived application "Coconut Water Preservation Process".', 'warning', '49.145.106.9'::inet, 'Archived Application', NULL, now() - interval '20 days'),
('d8000000-0000-4000-8000-000000001702', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', 'E. N. Dellava archived application "PACIFIC TRADERS".', 'warning', '112.198.45.23'::inet, 'Archived Application', NULL, now() - interval '12 days'),
('d8000000-0000-4000-8000-000000001703', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'G. V. Ong archived client "Pacific Traders Co. Ltd.".', 'warning', '49.145.106.9'::inet, 'Archived Client', NULL, now() - interval '12 days'),
('d8000000-0000-4000-8000-000000001704', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'G. V. Ong archived application "Automatic Filter for Aquariums".', 'warning', '49.145.106.9'::inet, 'Archived Application', NULL, now() - interval '2 days'),
('d8000000-0000-4000-8000-000000001705', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'G. V. Ong archived client "John Doe".', 'warning', '49.145.106.9'::inet, 'Archived Client', NULL, now() - interval '2 days');

INSERT INTO private.audit_logs (log_id, actor_id, details, severity_level, ip_address, event_type, changes, "timestamp") VALUES
('d8000000-0000-4000-8000-000000001801', NULL, 'Failed sign-in attempt for unknown account "finance@dmvipconsulting.com" from 112.198.45.22.', 'danger', '112.198.45.22'::inet, 'Failed Login', NULL, now() - interval '25 days'),
('d8000000-0000-4000-8000-000000001802', NULL, 'Failed sign-in attempt for "patents@dmvipconsulting.com" (incorrect password) from 203.177.45.99.', 'danger', '203.177.45.99'::inet, 'Failed Login', NULL, now() - interval '18 days'),
('d8000000-0000-4000-8000-000000001803', NULL, 'Account "patents@dmvipconsulting.com" locked for 15 minutes after repeated failed sign-ins.', 'danger', '203.177.45.99'::inet, 'Login Lockout', NULL, now() - interval '18 days'),
('d8000000-0000-4000-8000-000000001804', NULL, 'Failed sign-in attempt for "unknown@example.com" from 49.145.106.8.', 'danger', '49.145.106.8'::inet, 'Failed Login', NULL, now() - interval '9 days'),
('d8000000-0000-4000-8000-000000001805', '5efc6e98-09ae-4ad9-9030-8b8920c3424f', 'G. V. Ong attempted input injection (script tag) in "remarks": "<script>alert(1)</script>"', 'warning', '49.145.106.9'::inet, 'Input Injection Attempt', NULL, now() - interval '7 days'),
('d8000000-0000-4000-8000-000000001806', '416728bb-dccc-4ed7-8b75-b8866b21d3cc', 'E. N. Dellava attempted to open the audit report without the reports.view permission.', 'warning', '112.198.45.23'::inet, 'Permission Verification Failed', NULL, now() - interval '4 days');

COMMIT;
