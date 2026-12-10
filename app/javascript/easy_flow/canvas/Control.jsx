import React from "react"
import { toggled } from "./choices"
import Input from "keystone_ui-react/src/Input.jsx"
import Select from "keystone_ui-react/src/Select.jsx"
import Checkbox from "keystone_ui-react/src/Checkbox.jsx"
import RadioCards from "keystone_ui-react/src/RadioCards.jsx"
import Button from "keystone_ui-react/src/Button.jsx"

const offered = (choices) =>
  (choices || []).map((choice) => (typeof choice === "object" ? choice : { value: choice, label: choice }))

const Control = ({ name, type, value, choices, onChange, onSettle, onPick, pictureUrl }) => {
  if (type === "picture") {
    return <div className="mb-3">
      {value && pictureUrl && <img src={pictureUrl} alt="The step's picture" style={{ maxWidth: "100%" }} />}
      {value && <Button type="button" variant="secondary" size="sm" data-remove-picture onClick={() => onSettle("")}>Remove picture</Button>}
      <input type="file" accept="image/*" onChange={(e) => e.target.files[0] && onPick(e.target.files[0])} />
    </div>
  }

  if (type === "boolean") return <Checkbox checked={Boolean(value)} onChange={(e) => onSettle(e.target.checked)} />

  if (type === "select" || type === "previous_step" || type === "from_step" || type === "any_step" || type === "flow") {
    return <Select className="mb-3" value={value ?? ""} onChange={(e) => onSettle(e.target.value)}>
      <option value=""></option>
      {offered(choices).map((choice) => <option key={choice.value} value={choice.value}>{choice.label}</option>)}
    </Select>
  }

  if (type === "radio_cards") {
    return <div data-radio-cards className="mb-3 [&_label]:flex-[1_1_7rem] [&_.ks-radio-card]:flex [&_.ks-radio-card]:h-full">
      <RadioCards name={name} value={value} options={choices || []} onChange={onSettle} />
    </div>
  }

  if (type === "multi_select") {
    const chosen = Array.isArray(value) ? value : []
    const toggle = (choice) => onSettle(toggled(chosen, choice))
    return <div style={{ display: "flex", flexWrap: "wrap", gap: 8 }}>
      {(choices || []).map((choice) => (
        <label key={choice} style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
          <Checkbox checked={chosen.includes(choice)} onChange={() => toggle(choice)} />
          <span>{choice}</span>
        </label>
      ))}
    </div>
  }

  if (type === "flows") {
    const chosen = Array.isArray(value) ? value : []
    return <div style={{ display: "flex", flexDirection: "column", gap: 4 }} className="mb-3">
      {offered(choices).map((choice) => (
        <label key={choice.value} style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
          <Checkbox checked={chosen.includes(choice.value)} onChange={() => onSettle(toggled(chosen, choice.value))} />
          <span>{choice.label}</span>
        </label>
      ))}
    </div>
  }

  if (type === "integer" || type === "float") {
    return <Input className="mb-3" type="number" step={type === "integer" ? "1" : "any"} value={value ?? ""}
                  onChange={(e) => onChange(e.target.value)} onBlur={(e) => onSettle(e.target.value)} />
  }

  return <Input className="mb-3" type="text" value={value ?? ""}
                onChange={(e) => onChange(e.target.value)} onBlur={(e) => onSettle(e.target.value)} />
}

export default Control
