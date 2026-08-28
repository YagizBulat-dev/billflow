import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import { createOpenRouterProxyHandler } from "./open_router_proxy";

admin.initializeApp({ projectId: process.env.GCLOUD_PROJECT });

const db = admin.firestore();

/**
 * When a new user is created, seed their data.
 */
export const onUserCreated = functions.auth.user().onCreate(async (user) => {
  const userId = user.uid;

  // Create user document
  await db.collection("users").doc(userId).set({
    displayName: user.displayName || "",
    email: user.email || "",
    currency: "TRY",
    locale: "tr",
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
  });

  // Seed categories
  const categories = [
    { name: "Elektrik", icon: "zap", color: 0xffe8a33d },
    { name: "Internet", icon: "wifi", color: 0xff1b6b6b },
    { name: "Kira", icon: "home", color: 0xff6366f1 },
    { name: "Su", icon: "droplets", color: 0xff2dd4bf },
    { name: "Sigorta", icon: "shield", color: 0xfff59e0b },
    { name: "Abonelik", icon: "play", color: 0xffe57373 },
    { name: "Market", icon: "store", color: 0xff22c55e },
    { name: "Ulasim", icon: "car", color: 0xffa855f7 },
  ];

  for (const cat of categories) {
    await db.collection("categories").doc(cat.name).set(cat);
  }

  // Seed demo bills
  const now = Date.now();
  const bills = [
    { billerName: "CK Enerji Bogazici", category: "Elektrik", amount: 1240, status: "pending", recurrence: "monthly", autopay: true },
    { billerName: "Turk Telekom", category: "Internet", amount: 450, status: "overdue", recurrence: "monthly", autopay: false },
    { billerName: "Emlak Konut", category: "Kira", amount: 6500, status: "paid", recurrence: "monthly", autopay: true },
    { billerName: "ISKI", category: "Su", amount: 312, status: "pending", recurrence: "monthly", autopay: true },
    { billerName: "Anadolu Sigorta", category: "Sigorta", amount: 2400, status: "pending", recurrence: "yearly", autopay: false },
    { billerName: "CarrefourSA", category: "Market", amount: 3400, status: "paid", recurrence: "monthly", autopay: false },
  ];

  for (let i = 0; i < bills.length; i++) {
    const b = bills[i];
    await db.collection("users").doc(userId).collection("bills").add({
      userId,
      ...b,
      dueDate: admin.firestore.Timestamp.fromDate(new Date(now + (i * 5 - 3) * 86400000)),
      notes: "",
      createdAt: admin.firestore.Timestamp.fromDate(new Date(now - 30 * 86400000)),
    });
  }

  // Seed subscriptions
  const subs = [
    { serviceName: "Netflix", category: "Eglence", amount: 199.99, billingCycle: "monthly" },
    { serviceName: "Spotify", category: "Eglence", amount: 59.99, billingCycle: "monthly" },
    { serviceName: "Adobe CC", category: "Yazilim", amount: 849, billingCycle: "monthly" },
    { serviceName: "Google One", category: "Yazilim", amount: 289.99, billingCycle: "yearly" },
  ];

  for (const s of subs) {
    await db.collection("users").doc(userId).collection("subscriptions").add({
      userId,
      billId: "",
      ...s,
      isActive: true,
      nextBillingDate: admin.firestore.Timestamp.fromDate(new Date(now + 14 * 86400000)),
      priceHistory: [s.amount],
      createdAt: admin.firestore.Timestamp.fromDate(new Date(now - 90 * 86400000)),
    });
  }

  // Seed budgets
  const budgets = [
    { category: "Faturalar", monthlyLimit: 7000 },
    { category: "Market", monthlyLimit: 4000 },
    { category: "Ulasim", monthlyLimit: 3000 },
    { category: "Abonelikler", monthlyLimit: 4000 },
  ];

  const currentMonth = new Date().getMonth() + 1;
  const currentYear = new Date().getFullYear();

  for (const b of budgets) {
    await db.collection("users").doc(userId).collection("budgets").add({
      userId,
      ...b,
      month: currentMonth,
      year: currentYear,
    });
  }

  functions.logger.info(`Seeded data for user ${userId}`);
});

/**
 * AI chat endpoint via Cloud Function.
 * In production, this would call Gemini/Claude API.
 */
export const aiChat = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "Login required");
  }

  const prompt = data.prompt as string;
  const userId = context.auth.uid;

  // Get user's financial data for context
  const billsSnap = await db.collection("users").doc(userId).collection("bills").get();
  const totalObligations = billsSnap.docs.reduce((sum, doc) => sum + (doc.data().amount || 0), 0);

  // Mock AI response (replace with real API call)
  const lowerPrompt = prompt.toLowerCase();
  let response: string;

  if (lowerPrompt.includes("tasarruf") || lowerPrompt.includes("kurtul")) {
    response = `Aboneliklerinizi inceledim:\n\nToplam yukumlulukleriniz: TL ${totalObligations.toFixed(0)}\nPotansiyel tasarruf: TL 380/ay`;
  } else if (lowerPrompt.includes("ode") || lowerPrompt.includes("borc")) {
    response = `Yaklasan odemeler:\nToplam yukumluluk: TL ${totalObligations.toFixed(0)}`;
  } else {
    response = `"${prompt}" sorunuzu analiz ediyorum. Toplam yukumlulukleriniz: TL ${totalObligations.toFixed(0)}`;
  }

  return { response };
});

/**
 * OpenAI-compatible authenticated proxy for the Flutter Web Agent Harness.
 * Set the OpenRouter API key via `firebase functions:config:set openrouter.apikey="..."`
 * It must never be placed in the Flutter bundle.
 *
 * Client protocol (see `lib/shared/services/ai_config.dart` and
 * `firebase_openrouter_transport.dart`):
 *   POST {base}/openRouterProxy/v1/chat/completions
 *   Authorization: Bearer <Firebase ID token>
 */
export const openRouterProxy = functions
  .region("us-central1")
  .runWith({
    timeoutSeconds: 120,
    invoker: "public",
  })
  .https.onRequest(
    createOpenRouterProxyHandler({
      verifyIdToken: (token) => admin.auth().verifyIdToken(token),
      getOpenRouterKey: () =>
        functions.config().openrouter?.apikey ?? process.env.OPENROUTER_API_KEY,
      fetchImpl: (input, init) => fetch(input, init),
      skipAuth: !!process.env.FUNCTIONS_EMULATOR,
    }),
  );
