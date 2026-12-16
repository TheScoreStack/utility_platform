import { Link } from "react-router-dom";
import type { ModuleDefinition } from "../modules/registry";
import { ChevronRight } from "../components/icons/ToolIcons";

interface ModuleHubProps {
  modules: ModuleDefinition[];
}

const ModuleHub = ({ modules }: ModuleHubProps) => (
  <div className="page">
    <h1 className="large-title">Tools</h1>

    {modules.length === 0 ? (
      <p className="text-muted">
        You don’t have access to any tools yet.
      </p>
    ) : (
      <ul className="group">
        {modules.map((module) => (
          <li key={module.id}>
            <Link to={module.path} className="group-row group-row--link">
              <span className="tool-tile" style={{ background: module.tint }}>
                {module.icon}
              </span>
              <span className="group-row__text">
                <span className="group-row__title">{module.name}</span>
                <span className="group-row__sub">{module.description}</span>
              </span>
              <ChevronRight className="group-row__chevron" />
            </Link>
          </li>
        ))}
      </ul>
    )}
  </div>
);

export default ModuleHub;
