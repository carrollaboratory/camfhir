import io
import zipfile
from argparse import ArgumentParser
from pathlib import Path, PurePosixPath

import httpx
from helpers.config import Config


def main():
    bootstrap = ArgumentParser(add_help=False)
    bootstrap.add_argument(
        "--config", type=str, default="config/dev.yaml", help="Config file for run"
    )
    boot_args, remaining_argv = bootstrap.parse_known_args()
    Config.config_filename = Path(boot_args.config)
    Config.configuration()

    parser = ArgumentParser(
        parents=[bootstrap],
        description="Pull down the dbt model from the linkml model repository",
    )

    parser.add_argument(
        "-m",
        "--model",
        choices=Config.value_for("model").keys(),
        help="Type of data to be pulled down",
        required=True,
    )

    args = parser.parse_args()
    model = Config.value_for(f"model.{args.model}")

    # the-caddie's gen-dbtmodel writes two properties files per model release:
    # *_sources.yml (for projects that read the warehouse, like this one) and
    # *_models.yml (for the project that builds it). We only need the sources.
    model_filename = "dbt/common_access_model_sources.yml"
    found = False

    print(f"Selected model: {args.model}")
    print(f"  -> {model['url']}")

    with httpx.Client(http2=True, follow_redirects=True) as client:
        response = client.get(model["url"])
        response.raise_for_status()
        destination = Path("dbt_transformations/models") / args.model

        archive_filename = model["url"].split("/")[-1]

        buffer = io.BytesIO(response.content)

        with zipfile.ZipFile(buffer, "r") as zip_ref:
            for file_info in zip_ref.infolist():
                path = PurePosixPath(file_info.filename)

                # Skip root directory entries
                if len(path.parts) <= 1:
                    continue

                relative_inner_path = str(PurePosixPath(*path.parts[1:]))

                # 3. Check if this file matches our target list
                if relative_inner_path == model_filename:
                    # Target destination on local disk
                    dest_path = destination / model_filename.split("/")[-1]
                    dest_path.parent.mkdir(parents=True, exist_ok=True)

                    # Extract just this single file data directly to disk
                    with zip_ref.open(file_info) as source_file:
                        with open(dest_path, "wb") as target_file:
                            target_file.write(source_file.read())
                    found = True

        if not found:
            raise SystemExit(f"{model_filename} not found in {archive_filename}")
        print(f"{model_filename} extracted to {destination}")


if __name__ == "__main__":
    main()
