// The ONLY file you edit to connect the website to your own accounts.
// The anon / publishable key is SAFE to put here: it is meant to be public.
// NEVER put the "service_role" / "secret" key in this file.
window.APP_CONFIG = {
  SUPABASE_URL: "https://fvwhpxstlcfgnuydscje.supabase.co",
  SUPABASE_ANON_KEY: "sb_publishable_TYz6JVyBYOQACRGSOMPzZA_BfGxRCxQ",

  // The chapter inbox where receipt photos get emailed (receipts are NOT stored in the website)
  CHAPTER_EMAIL: "quaestor.lambdatheta@gmail.com",

  // Optional: link to your Google Sheet so the Quaestor gets an "Open Google Sheet" button
  SHEET_URL: "https://docs.google.com/spreadsheets/d/1yY_1DpZiC4a1L3i8z_vFPXFjZ-4QQEILWOlJP4GXviM/edit?gid=1906923408#gid=1906923408",

  // Push notifications (public key, safe to show)
  VAPID_PUBLIC_KEY: "BPDglErGmZPTMNCkwoxv-pMRckoEQp_HN3koXjW0Oa3vbkYkinsih5A7jGbWFlDiF9QOJyTrh9Iv8mTbLkd9RlE"
};
