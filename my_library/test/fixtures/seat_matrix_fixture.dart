/// Captured from a real `select public.seat_matrix(...)` call against the
/// migrations in `supabase/migrations` (see `supabase/tests/test_backend.py`).
///
/// Keeping the fixture as real backend output means these parsing tests fail
/// if the RPC shape and the Dart models ever drift apart.
library;

// ignore_for_file: lines_longer_than_80_chars
const String seatMatrixJson = r'''
{
  "library_id": "library-fixture",
  "seats": [
    {
      "allocations": [
        {
          "allocated_at": "2026-11-12T02:44:29.281819+00:00",
          "allocated_by_name": "Fixture Owner",
          "batch_end_time": "12:00:00",
          "batch_id": "batch-morning",
          "batch_name": "Morning",
          "batch_start_time": "06:00:00",
          "id": "A-1-alloc-1",
          "started_on": "2026-11-01",
          "student_id": "student-ram",
          "student_mobile": "9876500001",
          "student_name": "Ram Sharma",
          "student_status": "active"
        },
        {
          "allocated_at": "2026-11-12T02:44:29.283707+00:00",
          "allocated_by_name": "Fixture Owner",
          "batch_end_time": "22:00:00",
          "batch_id": "batch-evening",
          "batch_name": "Evening",
          "batch_start_time": "14:00:00",
          "id": "A-1-alloc-2",
          "started_on": "2026-11-02",
          "student_id": "student-geeta",
          "student_mobile": "9876500002",
          "student_name": "Geeta Verma",
          "student_status": "active"
        }
      ],
      "batch_id": null,
      "batch_name": null,
      "id": "seat-A-1",
      "is_active": true,
      "label": "A-1",
      "notes": "",
      "sort_order": 1
    },
    {
      "allocations": [],
      "batch_id": null,
      "batch_name": null,
      "id": "seat-A-2",
      "is_active": true,
      "label": "A-2",
      "notes": "",
      "sort_order": 2
    },
    {
      "allocations": [],
      "batch_id": null,
      "batch_name": null,
      "id": "seat-A-3",
      "is_active": true,
      "label": "A-3",
      "notes": "",
      "sort_order": 3
    },
    {
      "allocations": [],
      "batch_id": null,
      "batch_name": null,
      "id": "seat-C-1",
      "is_active": false,
      "label": "C-1",
      "notes": "",
      "sort_order": 0
    }
  ],
  "summary": {
    "active_allocations": 2,
    "active_seats": 3,
    "available_seats": 2,
    "disabled_seats": 1,
    "occupied_seats": 1,
    "total_seats": 4
  }
}
''';
