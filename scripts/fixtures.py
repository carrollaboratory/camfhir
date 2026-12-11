import io
import shutil
import tarfile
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
        parents=[bootstrap], description="Pull fixture data into dbt for tests"
    )

    parser.add_argument(
        "-p",
        "--profile",
        choices=Config.value_for("test-profile").keys(),
        help="Type of data to be pulled down",
        required=True,
    )

    args = parser.parse_args()
    profile = Config.value_for(f"test-profile.{args.profile}")
    print(f"Selected profile: {args.profile} ({profile['description']})")
    print(f"  -> {profile['url']}")

    with httpx.Client(http2=True, follow_redirects=True) as client:
        response = client.get(profile["url"])
        response.raise_for_status()
        destination = Path("fixtures") / args.profile

        if destination.exists():
            print(f"Removing existing fixture data: {destination}")
            shutil.rmtree(destination)

        archive_filename = profile["url"].split("/")[-1]

        buffer = io.BytesIO(response.content)
        with tarfile.open(fileobj=buffer, mode="r:gz") as tar_ref:
            members_to_extract = []

            for member in tar_ref.getmembers():
                path = PurePosixPath(member.name)

                # Skip the root directory itself
                if len(path.parts) <= 1:
                    continue

                # Strip the top level directory
                member.name = str(PurePosixPath(*path.parts[1:]))
                members_to_extract.append(member)

            members_to_extract.sort(key=lambda m: len(m.name))
            tar_ref.extractall(destination, members=members_to_extract, filter="data")

        with (destination / "WARNING.md").open("wt") as outf:
            outf.write(
                """The contents of this directory are populated via automation and are subject to regular removal.
                \nDo not add files to this directory or anyplace inside it!\n"""
            )
        print(f"{archive_filename} extracted to {destination}")


if __name__ == "__main__":
    main()
