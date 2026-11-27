"use client";

import { useEffect, useState } from "react";
import { cn } from "./ui";

const STORAGE_KEY = "sf-demo-privacy";

/** Common 2-word capitalized UI/domain phrases that should never be treated as person names. */
const UI_PHRASES = new Set([
  "Cold Leads",
  "Warm Leads",
  "Hot Leads",
  "New Leads",
  "All Leads",
  "Open Deal",
  "Organic Search",
  "Meta Ads",
  "Google Ads",
  "Demo Privacy",
  "Change Orders",
  "Work Orders",
  "Job Costing",
  "Next Step",
  "Best Fit",
  "Open Times",
  "Outside Hours",
  "After Sending",
  "Create Lead",
  "Archive Lead",
  "Book Estimate",
  "Send Text",
  "Send Email",
  "Ask Asmaa",
  "Asmaa AI",
  "Reply Ready",
  "Needs Attention",
  "Waiting On",
  "New To",
  "First Text",
  "Outgoing Call",
  "Incoming Call",
  "Missed Call",
  "Interior Painting",
  "Exterior Painting",
  "Cabinet Painting",
  "Commercial Painting",
  "Tomorrow Morning",
  "Sign Out",
  "Document Templates",
  "Customer Proposal",
  "Proposal Sent",
  "Job Won",
  "Estimate Booked",
  "Flow Step",
  "Quiet Since",
  "Our Texts",
  "Came In",
  "No Reply",
  "Due Now",
  "Draft Ready",
  "Auto Send",
  "Dead End",
  "Lead Came",
  "Failed To",
  "Marked No",
  "Not Sent",
  "Hold To",
]);

const SKIP_TAGS = new Set(["SCRIPT", "STYLE", "NOSCRIPT", "TEXTAREA", "INPUT", "CODE", "PRE", "NAV", "HEADER", "H1"]);

/** Masks sensitive PII in a visible text string for demo recordings. */
function redactText(raw: string): string {
  if (!raw || !raw.trim()) return raw;
  let out = raw;

  // 1. Emails: fully block (e.g. jane.doe@example.com -> ••••••@••••.•••)
  out = out.replace(/\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b/g, "••••••@••••.•••");

  // 2. North American phone numbers: fully block (e.g. (555) 555-0199 -> (•••) •••-••••)
  out = out.replace(/(\+?1[\s.-]?)?\(?\d{3}\)?[\s.-]?\d{3}[\s.-]?\d{4}\b/g, "(•••) •••-••••");

  // 3. Canadian postal codes: fully block (e.g. A1A 1A1 -> ••• •••)
  out = out.replace(/\b[ABCEGHJ-NPRSTVXY]\d[ABCEGHJ-NPRSTV-Z][\s-]?\d[ABCEGHJ-NPRSTV-Z]\d\b/gi, "••• •••");

  // 4. Street addresses: fully block number + street name (e.g. 123 Maple Street -> ••• •••••••)
  out = out.replace(
    /\b\d{1,5}[A-Za-z]?(?:-\d{1,5})?\s+[A-Z][A-Za-z'.-]+(?:\s+[A-Z][A-Za-z'.-]+){0,2}\s+(?:St|Street|Ave|Avenue|Rd|Road|Dr|Drive|Cres|Crescent|Cir|Circle|Blvd|Boulevard|Ln|Lane|Ct|Court|Way|Pl|Place|Pkwy|Parkway|Terr|Terrace|Trail|Trl)\b\.?/g,
    "••• •••••••",
  );

  // 5. Last names in "First Last" pairs, including McGerry, O'Brien, DeLuca, hyphenated names
  out = out.replace(/\b([A-Z][a-z]{1,18})\s+([A-Z][A-Za-z'-]{1,24})\b/g, (match, first: string, last: string) => {
    if (UI_PHRASES.has(match)) return match;
    if (
      /^(Mon|Tue|Wed|Thu|Fri|Sat|Sun|Ottawa|Toronto|Montreal|Ontario|Canada|North|South|East|West|Upper|Lower|Appointment|Appointments|Sales|Pipeline|Communication|Communications|Service|ServiceFlow|Board|Playbook|Overview|Scoreboard|Dashboard|Estimate|Customer|Client|Reminder|Best|Cold|Warm|Hot|New|All|Open|Closed|Active|Pending|Paused|Due|Next|First|Last|Total|No|Not|Auto|Manual|Stage|Stages|Status|Source|Channel|Phone|Email|Address|History|Labels|Notes|Tasks|Calls|Texts|Messages|Proposals|Invoices|Jobs|Deals|Leads|Contacts|Settings|Workflow|Workflows|Flow|Flows|Calendar|Schedule|Timesheets|Reports|Metrics|Employees|Projects|Photos|Documents|Templates|Quick|Action|Actions|Summary|Transcript|Recording|Voicemail|Inbound|Outbound|Incoming|Outgoing|Missed|Answered|Unanswered|Review|Booked|Archived|Waiting|Needs|Reply|Draft|Follow|Change|Work|Job|Meta|Google|Organic|Direct|Referral|Website|Interior|Exterior|Cabinet|Commercial|Demo|Privacy|Sign|Log|Add|Edit|Create|Delete|Save|Send|Hold|Show|Hide|Clear|Reset|Retry|Use|Pick|Set|Off|On|Hey|Heyy|Hi|Hello|Thanks|Thank|Sorry|Just|Would|Could|Should|Please|Happy|Good|Great|Sounds|Looking|Still|Nothing|Something|Anything|Everything)$/.test(
        first,
      ) ||
      /^(Street|Avenue|Road|Drive|Crescent|Circle|Boulevard|Lane|Court|Place|Parkway|Terrace|Trail|Leads|Lead|Deal|Deals|Search|Ads|Painting|Painters|Estimate|Estimates|Scheduled|Schedule|Text|Texts|Email|Emails|Call|Calls|Step|Steps|Order|Orders|Sent|Booked|Won|Lost|Closed|Archived|Ready|Hours|Minutes|Days|Weeks|Months|Today|Tomorrow|Friday|Monday|Tuesday|Wednesday|Thursday|Saturday|Sunday|Fit|Follow|Followup|Reply|Replies|Reminder|Reminders|Customer|Customers|Client|Clients|Proposal|Proposals|Invoice|Invoices|Job|Jobs|Task|Tasks|Note|Notes|Label|Labels|History|Settings|Workflow|Workflows|Flow|Flows|Pipeline|Panel|Board|Playbook|Overview|Scoreboard|Dashboard|Rule|Rules|Mode|View|Time|Times|Date|Dates|Only|Now|Due|Off|On|In|Out|Up|Down|To|For|From|With|By|At|Of|ON|QC|BC|AB|AI|AM|PM)$/.test(
        last,
      )
    ) {
      return match;
    }
    return `${first[0].toUpperCase()}*******`;
  });

  // 6. Standalone 2-word names with lowercase first or last name (e.g. "alex smith", "Sam Taylor" -> "T*******")
  const standalone = out.trim().match(/^([A-Za-z][a-z'-]{1,18})\s+([A-Za-z][A-Za-z'-]{1,24})$/);
  if (standalone) {
    const [, first, last] = standalone;
    const fLow = first.toLowerCase();
    const lLow = last.toLowerCase();
    if (
      !/^(open|create|archive|book|send|ask|next|waiting|new|first|outgoing|incoming|missed|interior|exterior|cabinet|commercial|tomorrow|sign|document|customer|proposal|job|estimate|flow|quiet|our|came|no|due|draft|auto|dead|lead|failed|marked|not|hold|show|hide|edit|delete|save|cancel|reset|clear|close|retry|other|add|move|wait|rule|text|call|cold|warm|hot|all|my|the|this|that|your|view|back|more|less|sort|filter|search|sync|demo|privacy|needs|reply|history|labels|phone|email|address|wants|touchpoints|calendar|settings|reports|metrics|inbox|deals|leads|jobs|tasks|schedule|photos|invoices|quotes|clients|contacts|employees|timesheets|workflows|pipeline|proposals|templates|projects|notifications|best|last|total|active|pending|paused|closed|review|booked|archived|change|work|meta|google|organic|direct|referral|website|log|use|pick|set|off|on|hey|heyy|hi|hello|thanks|thank|sorry|just|would|could|should|please|happy|good|great|sounds|looking|still|nothing|something|anything|everything)$/.test(
        fLow,
      ) &&
      !/^(lead|leads|deal|deals|call|calls|text|texts|email|emails|step|steps|time|times|date|dates|hour|hours|day|days|week|weeks|month|months|min|mins|sec|secs|now|ago|left|out|in|on|off|up|down|to|for|from|with|by|at|of|or|and|it|is|be|are|was|were|has|have|had|sent|ready|booked|won|closed|archived|paused|queued|due|draft|reply|replies|note|notes|file|files|photo|photos|video|videos|order|orders|painting|estimate|proposal|invoice|job|jobs|task|tasks|user|users|card|cards|flow|flows|rule|rules|path|paths|mode|view|list|grid|menu|bar|tab|tabs|item|items|more|less|all|none|any|only|here|there|below|above|today|tomorrow|yesterday|fit|scheduled|schedule|follow|followup|reminder|reminders|customer|customers|client|clients|street|avenue|road|drive|crescent|circle|boulevard|lane|court|place|parkway|terrace|trail)$/.test(
        lLow,
      )
    ) {
      out = out.replace(standalone[0], `${first[0].toUpperCase()}*******`);
    }
  }

  return out;
}

const originals = new WeakMap<Text, string>();

function shouldSkip(node: Node): boolean {
  let el: HTMLElement | null = node.parentElement;
  while (el) {
    if (SKIP_TAGS.has(el.tagName)) return true;
    if (el.dataset?.demoPrivacyIgnore === "1") return true;
    if (el.isContentEditable) return true;
    el = el.parentElement;
  }
  return false;
}

function isExplicitName(node: Node): boolean {
  let el: HTMLElement | null = node.parentElement;
  while (el) {
    if (el.dataset?.demoName === "1") return true;
    el = el.parentElement;
  }
  return false;
}

function maskTextNode(textNode: Text) {
  if (shouldSkip(textNode)) return;
  const val = textNode.nodeValue ?? "";
  if (!val.trim()) return;
  const masked = isExplicitName(textNode)
    ? `${val.trim()[0].toUpperCase()}*******`
    : redactText(val);
  if (masked !== val) {
    if (!originals.has(textNode)) originals.set(textNode, val);
    textNode.nodeValue = masked;
  }
}

function applyMask(root: Node) {
  const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
  let current = walker.nextNode();
  while (current) {
    maskTextNode(current as Text);
    current = walker.nextNode();
  }
}

function restoreAll(root: Node) {
  const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
  let current = walker.nextNode();
  while (current) {
    const textNode = current as Text;
    const orig = originals.get(textNode);
    if (orig !== undefined) {
      textNode.nodeValue = orig;
      originals.delete(textNode);
    }
    current = walker.nextNode();
  }
}

export function DemoPrivacyDial() {
  const [enabled, setEnabled] = useState(false);

  // Hydrate saved preference
  useEffect(() => {
    try {
      if (localStorage.getItem(STORAGE_KEY) === "1") setEnabled(true);
    } catch {
      // ignore storage errors
    }
  }, []);

  // Keyboard shortcut: Shift + Cmd/Ctrl + P
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if ((e.metaKey || e.ctrlKey) && e.shiftKey && e.key.toLowerCase() === "p") {
        e.preventDefault();
        setEnabled((prev) => {
          const next = !prev;
          try {
            localStorage.setItem(STORAGE_KEY, next ? "1" : "0");
          } catch {
            // ignore
          }
          return next;
        });
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, []);

  // Apply/observe masking when enabled; restore cleanly when disabled
  useEffect(() => {
    if (!enabled) {
      restoreAll(document.body);
      return;
    }

    applyMask(document.body);

    const observer = new MutationObserver((mutations) => {
      for (const m of mutations) {
        if (m.type === "characterData" && m.target.nodeType === Node.TEXT_NODE) {
          maskTextNode(m.target as Text);
        } else if (m.type === "childList") {
          for (const added of m.addedNodes) {
            if (added.nodeType === Node.TEXT_NODE) {
              maskTextNode(added as Text);
            } else if (added.nodeType === Node.ELEMENT_NODE) {
              applyMask(added);
            }
          }
        }
      }
    });

    observer.observe(document.body, {
      subtree: true,
      childList: true,
      characterData: true,
    });

    return () => {
      observer.disconnect();
    };
  }, [enabled]);

  const toggle = () => {
    setEnabled((prev) => {
      const next = !prev;
      try {
        localStorage.setItem(STORAGE_KEY, next ? "1" : "0");
      } catch {
        // ignore
      }
      return next;
    });
  };

  return (
    <div
      data-demo-privacy-ignore="1"
      className="mt-auto border-t border-[var(--color-border)] px-3 py-2.5"
    >
      <button
        type="button"
        role="switch"
        aria-checked={enabled}
        onClick={toggle}
        title="Hide customer emails, phone endings, addresses, and last names for demo recordings (⇧⌘P)"
        className={cn(
          "flex w-full items-center justify-between gap-2 rounded-lg px-2 py-1.5 text-[12px] font-medium transition-colors outline-none focus-visible:shadow-[var(--focus-ring)]",
          enabled
            ? "bg-[var(--color-brand-soft)] text-[var(--color-brand-strong)]"
            : "text-[var(--color-muted)] hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)]",
        )}
      >
        <span className="inline-flex min-w-0 items-center gap-2">
          <svg
            aria-hidden="true"
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            strokeWidth="1.8"
            strokeLinecap="round"
            strokeLinejoin="round"
            className="h-4 w-4 shrink-0"
          >
            {enabled ? (
              <>
                <path d="M17.94 17.94A10.07 10.07 0 0 1 12 20c-7 0-11-8-11-8a18.45 18.45 0 0 1 5.06-5.94" />
                <path d="M9.9 4.24A9.12 9.12 0 0 1 12 4c7 0 11 8 11 8a18.5 18.5 0 0 1-2.16 3.19" />
                <path d="M1 1l22 22" />
              </>
            ) : (
              <>
                <path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z" />
                <circle cx="12" cy="12" r="3" />
              </>
            )}
          </svg>
          <span className="truncate">Demo privacy</span>
        </span>
        <span
          className={cn(
            "relative inline-flex h-[18px] w-8 shrink-0 items-center rounded-full transition-colors",
            enabled ? "bg-[var(--color-brand)]" : "bg-[var(--color-border-strong)]",
          )}
        >
          <span
            className={cn(
              "inline-block h-3.5 w-3.5 rounded-full bg-white shadow-xs transition-transform",
              enabled ? "translate-x-[15px]" : "translate-x-[2px]",
            )}
          />
        </span>
      </button>
    </div>
  );
}
