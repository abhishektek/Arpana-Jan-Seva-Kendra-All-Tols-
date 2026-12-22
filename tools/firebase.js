import { initializeApp } from "https://www.gstatic.com/firebasejs/13.5.1/firebase-app.js";
import { getAnalytics, isSupported } from "https://www.gstatic.com/firebasejs/13.5.1/firebase-analytics.js";

const firebaseConfig = {
  apiKey: "AIzaSyAEuA1NYBTJSDzPgBG4aUfTjdBDFqopPic",
  authDomain: "arpana-tols.firebaseapp.com",
  projectId: "arpana-tols",
  storageBucket: "arpana-tols.firebasestorage.app",
  messagingSenderId: "779141603465",
  appId: "1:779141603465:web:ee181559fe9ff15c39e658",
  measurementId: "G-HNWZPYGLQ3"
};

const app = initializeApp(firebaseConfig);
isSupported().then(ok => { if (ok) getAnalytics(app); });

