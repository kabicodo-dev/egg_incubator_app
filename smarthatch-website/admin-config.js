'use strict';

// Administrator account defaults for the first-time setup screen.
//
// Edit the two values below to pre-fill the setup form with your own details.
// Leave them empty ("") to start with blank fields.
//
// IMPORTANT
// - This file is served publicly, so anything written here can be read by anyone.
// - Never add a password here. The administrator chooses the password once in the
//   "Set up administrator access" screen, and it is stored only as a PBKDF2 hash
//   in that browser's storage.
// - An account created here stays in that one browser profile. Clearing site data
//   or using another browser requires setting it up again.
const ADMIN_ACCESS = Object.freeze({
  name: '',
  email: ''
});
