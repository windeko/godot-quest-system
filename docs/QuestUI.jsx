import { useState, useEffect, useCallback, useRef } from "react";

// ─── Color Palette (extracted from Wrong Universe screenshots) ───
const C = {
  bg: "#080c18",
  bgPanel: "rgba(8, 16, 32, 0.92)",
  bgPanelLight: "rgba(12, 24, 48, 0.85)",
  border: "rgba(0, 200, 255, 0.25)",
  borderBright: "rgba(0, 200, 255, 0.5)",
  accent: "#00c8ff",
  accentDim: "rgba(0, 200, 255, 0.15)",
  accentGlow: "rgba(0, 200, 255, 0.3)",
  button: "#00bfa5",
  buttonHover: "#00e0c0",
  textPrimary: "#e8edf5",
  textSecondary: "#8a9bb5",
  textMuted: "#4a5a75",
  gold: "#ffc107",
  green: "#4caf50",
  red: "#f44336",
  orange: "#ff9800",
  purple: "#b388ff",
  cyan: "#00e5ff",
  // Rarity colors matching your shop UI
  rarityCommon: "#4a90d9",
  rarityUncommon: "#4caf50",
  rarityRare: "#ff9800",
  rarityLegendary: "#f44336",
};

// ─── Sample Data ───
const SAMPLE_QUESTS = [
  {
    id: "solari_question",
    title: "THE SOLARI QUESTION",
    type: "MAIN",
    status: "ACTIVE",
    description: "Investigate the anomalous signal detected near the Solari border. The crew suspects it may be connected to the recent faction tensions.",
    steps: [
      { id: "investigate", name: "Investigate the signal source", status: "COMPLETED", hidden: false },
      { id: "contact_solari", name: "Make contact with Solari representatives", status: "ACTIVE", hidden: false, hint: "Sensor data suggests a Solari outpost near coordinates 47-Sigma. Perhaps we should visit." },
      { id: "negotiate", name: "Negotiate at Station Vega", status: "LOCKED", hidden: false },
      { id: "spy_route", name: "???", status: "LOCKED", hidden: true },
    ],
    rewards: [
      { type: "XP", amount: 500 },
      { type: "FACTION_REP", target: "Solari Enclave", amount: 5 },
    ],
  },
  {
    id: "reys_memory",
    title: "FRAGMENTS OF REY",
    type: "SIDE",
    status: "ACTIVE",
    description: "Rey has been having recurring dreams about a place she can't identify. Help her trace the origin of these memories.",
    steps: [
      { id: "talk_rey", name: "Talk to Rey about the dreams", status: "COMPLETED", hidden: false },
      { id: "find_artifact", name: "Locate the memory fragment", status: "ACTIVE", hidden: false, hint: "Rey mentioned crystalline structures. The cargo manifest from Nexus-7 had similar materials listed." },
      { id: "decrypt", name: "Decrypt the fragment", status: "LOCKED", hidden: false },
    ],
    rewards: [
      { type: "CREW_TRUST", target: "Rey", amount: 4 },
      { type: "UNLOCK", target: "Rey's backstory chapter 2" },
    ],
  },
  {
    id: "sh77_upgrade",
    title: "CORE PROTOCOL",
    type: "SIDE",
    status: "ACTIVE",
    description: "Sh-77 has detected a compatible upgrade module in a nearby derelict. The module could enhance navigation systems, but extraction is risky.",
    steps: [
      { id: "scan_derelict", name: "Scan the derelict ship", status: "COMPLETED", hidden: false },
      { id: "board", name: "Board and locate the module", status: "COMPLETED", hidden: false },
      { id: "extract", name: "Extract the upgrade module", status: "ACTIVE", hidden: false, hint: "The module is in the engineering bay. Watch for unstable power conduits." },
    ],
    rewards: [
      { type: "CREW_TRUST", target: "Sh-77", amount: 3 },
      { type: "UNLOCK", target: "Enhanced navigation" },
    ],
  },
];

const SAMPLE_NOTIFICATIONS = [
  { id: 1, type: "quest_started", title: "CORE PROTOCOL", message: "New mission available", time: "2m ago", icon: "+" },
  { id: 2, type: "step_completed", title: "THE SOLARI QUESTION", message: "Signal source identified", time: "5m ago", icon: "\u2713" },
  { id: 3, type: "reward", title: "REWARD RECEIVED", message: "+200 XP, +2 Solari Rep", time: "5m ago", icon: "\u2605" },
  { id: 4, type: "crew_trust", title: "CREW TRUST", message: "Zin'tara trusts you more (+2)", time: "8m ago", icon: "\u2665" },
];

// ─── Utility Components ───

const GlowLine = ({ color = C.accent, width = "100%", opacity = 0.5 }) => (
  <div style={{
    width, height: "1px",
    background: `linear-gradient(90deg, transparent, ${color}, transparent)`,
    opacity,
    margin: "8px 0",
  }} />
);

const TypeBadge = ({ type }) => (
  <span style={{
    display: "inline-block",
    padding: "2px 10px",
    fontSize: "10px",
    fontWeight: 700,
    letterSpacing: "1.5px",
    borderRadius: "2px",
    background: type === "MAIN" ? "rgba(255, 193, 7, 0.15)" : "rgba(0, 200, 255, 0.1)",
    color: type === "MAIN" ? C.gold : C.accent,
    border: `1px solid ${type === "MAIN" ? "rgba(255, 193, 7, 0.3)" : "rgba(0, 200, 255, 0.2)"}`,
  }}>
    {type}
  </span>
);

const RewardTag = ({ reward }) => {
  const config = {
    XP: { color: C.purple, icon: "\u2726", label: `+${reward.amount} XP` },
    MONEY: { color: C.gold, icon: "\u25CF", label: `+${reward.amount} c` },
    FACTION_REP: { color: C.cyan, icon: "\u25B2", label: `+${reward.amount} ${reward.target}` },
    CREW_TRUST: { color: C.green, icon: "\u2665", label: `+${reward.amount} ${reward.target}` },
    ITEM: { color: C.orange, icon: "\u25A0", label: reward.target },
    UNLOCK: { color: C.accent, icon: "\u26BF", label: reward.target },
  };
  const c = config[reward.type] || config.XP;
  return (
    <span style={{
      display: "inline-flex",
      alignItems: "center",
      gap: "4px",
      padding: "2px 8px",
      fontSize: "11px",
      borderRadius: "3px",
      background: `${c.color}15`,
      color: c.color,
      border: `1px solid ${c.color}30`,
      marginRight: "4px",
      marginBottom: "4px",
    }}>
      <span>{c.icon}</span> {c.label}
    </span>
  );
};

// ─── Notification Toast ───

const NotificationToast = ({ notification, onDismiss, index }) => {
  const typeConfig = {
    quest_started: { color: C.accent, bg: C.accentDim, label: "NEW MISSION" },
    step_completed: { color: C.green, bg: "rgba(76, 175, 80, 0.1)", label: "OBJECTIVE COMPLETE" },
    reward: { color: C.gold, bg: "rgba(255, 193, 7, 0.1)", label: "REWARD" },
    crew_trust: { color: C.green, bg: "rgba(76, 175, 80, 0.1)", label: "CREW" },
    atlas_hint: { color: C.accent, bg: C.accentDim, label: "ATLAS" },
  };
  const cfg = typeConfig[notification.type] || typeConfig.quest_started;

  return (
    <div
      onClick={() => onDismiss(notification.id)}
      style={{
        position: "absolute",
        bottom: `${16 + index * 90}px`,
        left: "16px",
        width: "320px",
        background: C.bgPanel,
        border: `1px solid ${cfg.color}40`,
        borderLeft: `3px solid ${cfg.color}`,
        borderRadius: "2px",
        padding: "12px 16px",
        cursor: "pointer",
        boxShadow: `0 4px 20px rgba(0,0,0,0.4)`,
        animation: "fadeSlideLeft 0.4s ease-out",
        zIndex: 90,
        transition: "opacity 0.3s",
      }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: "8px", marginBottom: "4px" }}>
        <span style={{
          width: "20px", height: "20px", borderRadius: "50%",
          background: cfg.bg, border: `1px solid ${cfg.color}40`,
          display: "flex", alignItems: "center", justifyContent: "center",
          fontSize: "11px", color: cfg.color,
        }}>{notification.icon}</span>
        <span style={{
          fontSize: "10px", fontWeight: 700, letterSpacing: "1.5px",
          color: cfg.color,
        }}>{cfg.label}</span>
        <span style={{ fontSize: "10px", color: C.textMuted, marginLeft: "auto" }}>
          {notification.time}
        </span>
      </div>
      <div style={{ fontSize: "13px", color: C.textPrimary, fontWeight: 500 }}>
        {notification.title}
      </div>
      <div style={{ fontSize: "12px", color: C.textSecondary, marginTop: "2px" }}>
        {notification.message}
      </div>
    </div>
  );
};

// ─── Step Hint Button (inline "?" next to substeps — triggers info notification) ───

const StepHintButton = ({ hint, onShowHint }) => {
  return (
    <button
      onClick={(e) => { e.stopPropagation(); onShowHint(hint); }}
      style={{
        width: "20px", height: "20px",
        borderRadius: "50%",
        background: "transparent",
        border: `1px solid ${C.border}`,
        color: C.textMuted,
        fontSize: "11px",
        fontWeight: 700,
        cursor: "pointer",
        display: "inline-flex", alignItems: "center", justifyContent: "center",
        padding: 0,
        transition: "all 0.2s ease",
        flexShrink: 0,
      }}
    >?</button>
  );
};

// ─── Ship Computer Panel ───

const ShipComputer = ({ quests, visible, onClose, onSelectQuest, selectedQuest, onShowHint }) => {
  if (!visible) return null;

  return (
    <div style={{
      position: "absolute",
      inset: 0,
      display: "flex",
      alignItems: "center",
      justifyContent: "center",
      zIndex: 200,
      animation: "fadeIn 0.2s ease-out",
    }} onClick={onClose}>
      <div
        onClick={e => e.stopPropagation()}
        style={{
          width: "780px",
          maxHeight: "520px",
          background: C.bgPanel,
          border: `1px solid ${C.border}`,
          borderRadius: "4px",
          overflow: "hidden",
          boxShadow: `0 0 60px rgba(0, 200, 255, 0.06), 0 20px 60px rgba(0,0,0,0.5)`,
        }}
      >
        {/* Header */}
        <div style={{
          padding: "14px 20px",
          borderBottom: `1px solid ${C.border}`,
          display: "flex", alignItems: "center", justifyContent: "space-between",
          background: "rgba(0, 200, 255, 0.03)",
        }}>
          <div style={{ display: "flex", alignItems: "center", gap: "12px" }}>
            <span style={{
              fontSize: "13px", fontWeight: 700, letterSpacing: "2.5px",
              color: C.textPrimary, textTransform: "uppercase",
            }}>ATLAS MISSION LOG</span>
            <span style={{
              fontSize: "10px", color: C.textMuted, letterSpacing: "1px",
            }}>SHIP COMPUTER // DECK 2</span>
          </div>
          <button onClick={onClose} style={{
            background: "none", border: `1px solid ${C.border}`,
            color: C.textMuted, padding: "4px 12px", borderRadius: "2px",
            cursor: "pointer", fontSize: "11px", letterSpacing: "1px",
          }}>CLOSE [ESC]</button>
        </div>

        <div style={{ display: "flex", height: "460px" }}>
          {/* Quest list */}
          <div style={{
            width: "280px",
            borderRight: `1px solid ${C.border}`,
            overflowY: "auto",
            padding: "8px",
          }}>
            {quests.map(q => (
              <div
                key={q.id}
                onClick={() => onSelectQuest(q.id)}
                style={{
                  padding: "12px 14px",
                  marginBottom: "4px",
                  borderRadius: "3px",
                  cursor: "pointer",
                  background: selectedQuest === q.id ? C.accentDim : "transparent",
                  border: `1px solid ${selectedQuest === q.id ? C.border : "transparent"}`,
                  transition: "all 0.15s",
                }}
              >
                <div style={{ display: "flex", alignItems: "center", gap: "8px", marginBottom: "6px" }}>
                  <TypeBadge type={q.type} />
                  <span style={{
                    fontSize: "10px", color: C.textMuted,
                    marginLeft: "auto",
                  }}>
                    {q.steps.filter(s => s.status === "COMPLETED" && !s.hidden).length}/
                    {q.steps.filter(s => !s.hidden).length}
                  </span>
                </div>
                <div style={{
                  fontSize: "13px", fontWeight: 600,
                  color: selectedQuest === q.id ? C.textPrimary : C.textSecondary,
                  letterSpacing: "0.5px",
                }}>
                  {q.title}
                </div>
                {/* Progress bar */}
                <div style={{
                  marginTop: "8px", height: "2px",
                  background: "rgba(255,255,255,0.05)",
                  borderRadius: "1px", overflow: "hidden",
                }}>
                  <div style={{
                    height: "100%",
                    width: `${(q.steps.filter(s => s.status === "COMPLETED" && !s.hidden).length / q.steps.filter(s => !s.hidden).length) * 100}%`,
                    background: q.type === "MAIN"
                      ? `linear-gradient(90deg, ${C.gold}, ${C.orange})`
                      : `linear-gradient(90deg, ${C.accent}, ${C.button})`,
                    transition: "width 0.3s",
                  }} />
                </div>
              </div>
            ))}
          </div>

          {/* Quest detail */}
          <div style={{ flex: 1, padding: "20px", overflowY: "auto" }}>
            {selectedQuest ? (() => {
              const q = quests.find(x => x.id === selectedQuest);
              if (!q) return null;
              return (
                <div>
                  <div style={{ display: "flex", alignItems: "center", gap: "10px", marginBottom: "4px" }}>
                    <TypeBadge type={q.type} />
                    <span style={{
                      fontSize: "10px",
                      color: q.status === "ACTIVE" ? C.green : C.textMuted,
                      fontWeight: 600, letterSpacing: "1px",
                    }}>{q.status}</span>
                  </div>
                  <h2 style={{
                    margin: "8px 0 6px",
                    fontSize: "18px", fontWeight: 700,
                    letterSpacing: "1.5px",
                    color: C.textPrimary,
                  }}>{q.title}</h2>
                  <p style={{
                    fontSize: "13px", lineHeight: 1.7,
                    color: C.textSecondary, margin: "0 0 20px",
                  }}>{q.description}</p>

                  <GlowLine />

                  {/* Steps */}
                  <div style={{
                    fontSize: "10px", fontWeight: 700,
                    letterSpacing: "2px", color: C.textMuted,
                    marginBottom: "12px", marginTop: "12px",
                  }}>ATLAS NOTES</div>

                  {q.steps.filter(s => !s.hidden).map((step, i) => (
                    <div key={step.id} style={{
                      display: "flex", alignItems: "flex-start", gap: "12px",
                      padding: "10px 0",
                      opacity: step.status === "LOCKED" ? 0.4 : 1,
                    }}>
                      {/* Status icon */}
                      <div style={{
                        width: "22px", height: "22px",
                        borderRadius: "50%",
                        border: `2px solid ${
                          step.status === "COMPLETED" ? C.green
                          : step.status === "ACTIVE" ? C.accent
                          : C.textMuted
                        }`,
                        background: step.status === "COMPLETED"
                          ? "rgba(76, 175, 80, 0.15)"
                          : "transparent",
                        display: "flex", alignItems: "center", justifyContent: "center",
                        fontSize: "12px",
                        color: step.status === "COMPLETED" ? C.green : C.textMuted,
                        flexShrink: 0,
                        marginTop: "1px",
                      }}>
                        {step.status === "COMPLETED" ? "\u2713" : step.status === "ACTIVE" ? "\u25CF" : ""}
                      </div>

                      <div style={{ flex: 1 }}>
                        <div style={{
                          display: "flex", alignItems: "center", gap: "8px",
                        }}>
                          <span style={{
                            fontSize: "13px",
                            color: step.status === "COMPLETED" ? C.textMuted
                              : step.status === "ACTIVE" ? C.textPrimary
                              : C.textMuted,
                            textDecoration: step.status === "COMPLETED" ? "line-through" : "none",
                            fontWeight: step.status === "ACTIVE" ? 500 : 400,
                          }}>
                            {step.status === "LOCKED" ? "..." : step.name}
                          </span>
                          {/* Inline ? hint button for steps with hints */}
                          {step.hint && step.status !== "LOCKED" && (
                            <StepHintButton hint={step.hint} onShowHint={onShowHint} />
                          )}
                        </div>
                      </div>
                    </div>
                  ))}

                  <GlowLine />

                  {/* Rewards */}
                  <div style={{
                    fontSize: "10px", fontWeight: 700,
                    letterSpacing: "2px", color: C.textMuted,
                    marginBottom: "10px", marginTop: "12px",
                  }}>PROJECTED OUTCOME</div>
                  <div style={{ display: "flex", flexWrap: "wrap" }}>
                    {q.rewards.map((r, i) => <RewardTag key={i} reward={r} />)}
                  </div>

                  {/* Cancel button for side quests */}
                  {q.type === "SIDE" && (
                    <div style={{ marginTop: "20px" }}>
                      <button style={{
                        background: "none",
                        border: `1px solid rgba(244, 67, 54, 0.3)`,
                        color: "rgba(244, 67, 54, 0.6)",
                        padding: "6px 16px",
                        borderRadius: "2px",
                        cursor: "pointer",
                        fontSize: "10px",
                        fontWeight: 600,
                        letterSpacing: "1.5px",
                        transition: "all 0.2s",
                      }}>ABANDON MISSION</button>
                    </div>
                  )}
                </div>
              );
            })() : (
              <div style={{
                height: "100%",
                display: "flex", alignItems: "center", justifyContent: "center",
                flexDirection: "column", gap: "8px",
              }}>
                <span style={{ fontSize: "24px", color: C.textMuted }}>{"<"} {">"}</span>
                <span style={{
                  fontSize: "12px", color: C.textMuted,
                  letterSpacing: "1px",
                }}>SELECT A MISSION</span>
              </div>
            )}
          </div>
        </div>
      </div>
    </div>
  );
};

// ─── Bottom Action Bar (matching your game's shop/crew/takeoff buttons) ───

const ActionBar = ({ onShipComputer, onHint }) => (
  <div style={{
    position: "absolute",
    bottom: "16px",
    right: "16px",
    display: "flex",
    gap: "8px",
    zIndex: 50,
  }}>
    {[
      { icon: "\u2630", label: "QUESTS", onClick: onShipComputer },
    ].map((btn, i) => (
      <button
        key={i}
        onClick={btn.onClick}
        style={{
          width: "64px", height: "64px",
          background: C.bgPanel,
          border: `1px solid ${C.border}`,
          borderRadius: "6px",
          display: "flex", flexDirection: "column",
          alignItems: "center", justifyContent: "center",
          gap: "4px", cursor: "pointer",
          transition: "all 0.2s",
          color: C.accent,
        }}
      >
        <span style={{ fontSize: "20px" }}>{btn.icon}</span>
        <span style={{
          fontSize: "9px", fontWeight: 700,
          letterSpacing: "1.5px", color: C.textSecondary,
        }}>{btn.label}</span>
      </button>
    ))}
  </div>
);

// ─── Main App ───

export default function QuestUI() {
  const [showComputer, setShowComputer] = useState(false);
  const [selectedQuest, setSelectedQuest] = useState("solari_question");
  const [notifications, setNotifications] = useState([]);
  const nextNotifId = useRef(100);

  const dismissNotification = (id) => {
    setNotifications(n => n.filter(x => x.id !== id));
  };

  const showAtlasHint = useCallback((hintText) => {
    const id = nextNotifId.current++;
    const notif = {
      id,
      type: "atlas_hint",
      title: "ATLAS",
      message: hintText,
      time: "now",
      icon: "A",
    };
    setNotifications(prev => [...prev, notif]);
    // Auto-dismiss after 6s
    setTimeout(() => {
      setNotifications(prev => prev.filter(x => x.id !== id));
    }, 6000);
  }, []);

  const triggerDemoNotifications = () => {
    setNotifications([]);
    SAMPLE_NOTIFICATIONS.forEach((notif, i) => {
      setTimeout(() => {
        setNotifications(prev => [...prev, notif]);
      }, i * 600);
    });
    // Auto-dismiss after 8s
    setTimeout(() => setNotifications([]), 10000);
  };

  return (
    <div style={{
      width: "100%",
      height: "100vh",
      background: C.bg,
      fontFamily: "'Segoe UI', 'Roboto', sans-serif",
      position: "relative",
      overflow: "hidden",
      color: C.textPrimary,
    }}>
      {/* CSS Animations */}
      <style>{`
        @keyframes fadeSlideUp {
          from { opacity: 0; transform: translateX(-50%) translateY(20px); }
          to { opacity: 1; transform: translateX(-50%) translateY(0); }
        }
        @keyframes fadeSlideLeft {
          from { opacity: 0; transform: translateX(-40px); }
          to { opacity: 1; transform: translateX(0); }
        }
        @keyframes fadeIn {
          from { opacity: 0; }
          to { opacity: 1; }
        }
        @keyframes pulse {
          0%, 100% { box-shadow: 0 0 20px ${C.accentGlow}, 0 0 40px rgba(0,200,255,0.1); }
          50% { box-shadow: 0 0 30px ${C.accentGlow}, 0 0 60px rgba(0,200,255,0.2); }
        }
        @keyframes scanLine {
          0% { top: 0; }
          100% { top: 100%; }
        }
        button:hover {
          filter: brightness(1.2);
        }
      `}</style>

      {/* Simulated game background */}
      <div style={{
        position: "absolute", inset: 0,
        background: `
          radial-gradient(ellipse at 20% 50%, rgba(0, 40, 80, 0.4) 0%, transparent 60%),
          radial-gradient(ellipse at 80% 30%, rgba(0, 20, 60, 0.3) 0%, transparent 50%),
          linear-gradient(180deg, #060a14 0%, #0a1020 50%, #060a14 100%)
        `,
      }}>
        {/* Stars */}
        {Array.from({ length: 60 }, (_, i) => (
          <div key={i} style={{
            position: "absolute",
            left: `${Math.random() * 100}%`,
            top: `${Math.random() * 100}%`,
            width: `${1 + Math.random() * 2}px`,
            height: `${1 + Math.random() * 2}px`,
            borderRadius: "50%",
            background: `rgba(${150 + Math.random() * 105}, ${180 + Math.random() * 75}, 255, ${0.2 + Math.random() * 0.5})`,
          }} />
        ))}
      </div>

      {/* Top nav bar (matching your game's WORLD / POLITIKY / FACTION nav) */}
      <div style={{
        position: "absolute", top: 0, left: 0, right: 0,
        height: "40px",
        background: "rgba(0, 0, 0, 0.5)",
        borderBottom: `1px solid ${C.border}`,
        display: "flex", alignItems: "center",
        padding: "0 16px",
        zIndex: 60,
      }}>
        <span style={{
          fontSize: "11px", letterSpacing: "1px",
          color: C.accent, cursor: "pointer", marginRight: "20px",
        }}>{"\u25CF"} SOLARI SPACE</span>
        <span style={{
          fontSize: "11px", letterSpacing: "1px",
          color: C.textMuted, marginRight: "20px",
        }}>FACTIONS: NEUTRAL</span>

        <div style={{ marginLeft: "auto", display: "flex", gap: "16px", alignItems: "center" }}>
          {/* Cargo capacity */}
          <div style={{ display: "flex", alignItems: "center", gap: "6px" }}>
            <span style={{ fontSize: "10px", fontWeight: 700, letterSpacing: "1.5px", color: C.textMuted }}>WEIGHT</span>
            <div style={{
              width: "80px", height: "8px",
              background: "rgba(255,255,255,0.08)",
              borderRadius: "2px", overflow: "hidden",
            }}>
              <div style={{
                width: "21%", height: "100%",
                background: `linear-gradient(90deg, ${C.accent}, ${C.button})`,
              }} />
            </div>
            <span style={{ fontSize: "11px", color: C.textPrimary, letterSpacing: "0.5px" }}>42/200 KG</span>
          </div>

          {/* Fuel */}
          <span style={{ fontSize: "11px", color: C.accent, letterSpacing: "1px" }}>
            FUEL: 50 / 50
          </span>

          {/* Credits */}
          <div style={{ display: "flex", alignItems: "center", gap: "4px" }}>
            <span style={{
              width: "12px", height: "12px", borderRadius: "50%",
              background: C.gold, display: "inline-block",
            }} />
            <span style={{ fontSize: "12px", fontWeight: 600, color: C.textPrimary }}>0</span>
          </div>

          {/* Demo controls */}
          <button
            onClick={triggerDemoNotifications}
            style={{
              background: C.accentDim,
              border: `1px solid ${C.border}`,
              color: C.accent,
              padding: "4px 12px",
              borderRadius: "2px",
              cursor: "pointer",
              fontSize: "10px",
              fontWeight: 600,
              letterSpacing: "1px",
            }}
          >DEMO</button>
        </div>
      </div>

      {/* ─── Notification Toasts ─── */}
      {notifications.map((n, i) => (
        <NotificationToast
          key={n.id}
          notification={n}
          onDismiss={dismissNotification}
          index={i}
        />
      ))}

      {/* ─── Bottom Action Bar ─── */}
      <ActionBar
        onShipComputer={() => setShowComputer(true)}
      />

      {/* ─── Ship Computer Overlay ─── */}
      <ShipComputer
        quests={SAMPLE_QUESTS}
        visible={showComputer}
        onClose={() => setShowComputer(false)}
        onSelectQuest={setSelectedQuest}
        selectedQuest={selectedQuest}
        onShowHint={showAtlasHint}
      />

    </div>
  );
}