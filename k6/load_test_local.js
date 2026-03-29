// Local smoke version of load_test.js — same logic, compressed stages (~90s total)
import http from "k6/http";
import { check, sleep } from "k6";

const ALB_URL = __ENV.ALB_URL || "http://localhost:8080";

export const options = {
  stages: [
    { duration: "10s", target: 10 },  // ramp up
    { duration: "30s", target: 50 },  // spike
    { duration: "20s", target: 50 },  // hold
    { duration: "10s", target: 10 },  // ramp down
    { duration: "20s", target: 0 },   // cool down
  ],
  thresholds: {
    http_req_duration: ["p(95)<500"],
    http_req_failed:   ["rate<0.01"],
  },
};

export default function () {
  const res = http.get(`${ALB_URL}/`);
  check(res, {
    "status is 200":         (r) => r.status === 200,
    "response has status ok":(r) => JSON.parse(r.body).status === "ok",
    "response time < 500ms": (r) => r.timings.duration < 500,
  });
  sleep(0.5);
}
